open Yojson.Safe.Util

let fail fmt = Printf.ksprintf failwith fmt
let assoc xs = `Assoc xs
let str s = `String s
let opt f = function None -> `Null | Some x -> f x
let now () = Unix.gettimeofday ()
let absolute p = if Filename.is_relative p then Filename.concat (Sys.getcwd ()) p else p
let field j k = try member k j with _ -> fail "Oggetto JSON atteso: %s" k
let text j = try to_string j with _ -> fail "Stringa JSON attesa"
let integer j = try to_int j with _ -> fail "Intero JSON atteso"
let array j = try to_list j with _ -> fail "Array JSON atteso"
let number = function
  | `Int n -> float_of_int n
  | `Float x when Float.is_finite x -> x
  | _ -> fail "Numero finito atteso"
let optional f = function `Null -> None | x -> Some (f x)
let rec eintr f = try f () with Unix.Unix_error (Unix.EINTR, _, _) -> eintr f
let close fd = try Unix.close fd with _ -> ()
let write_all fd s =
  let bytes = Bytes.of_string s in
  let rec loop pos =
    if pos < Bytes.length bytes then (
      let n = eintr (fun () -> Unix.write fd bytes pos (Bytes.length bytes - pos)) in
      if n = 0 then fail "Scrittura incompleta";
      loop (pos + n))
  in loop 0
let read_file p =
  let ic = open_in_bin p in
  Fun.protect ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))
let rec mkdir p =
  if Sys.file_exists p then (
    if not (Sys.is_directory p) then fail "%s non è una directory" p)
  else (
    let parent = Filename.dirname p in
    if parent <> p then mkdir parent;
    try Unix.mkdir p 0o700 with Unix.Unix_error (Unix.EEXIST, _, _) -> ())
let fsync_dir p =
  let fd = Unix.openfile p [Unix.O_RDONLY; Unix.O_CLOEXEC] 0 in
  Fun.protect ~finally:(fun () -> close fd) (fun () -> Unix.fsync fd)
let atomic_json path json =
  let tmp = path ^ ".tmp" in
  let fd = Unix.openfile tmp
      [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o600 in
  Fun.protect ~finally:(fun () -> close fd) (fun () ->
      write_all fd (Yojson.Safe.to_string json ^ "\n"); Unix.fsync fd);
  Unix.rename tmp path;
  fsync_dir (Filename.dirname path)

type job = {
  id : string; program : string; args : string list; cwd : string;
  dependencies : string list; max_attempts : int;
  retry_delay : float; timeout : float;
}
type attempt = {
  number : int; started_at : float; stdout : string; stderr : string;
  mutable finished_at : float option; mutable result : Yojson.Safe.t;
}
type item = {
  job : job; mutable status : string; mutable attempts : attempt list;
  mutable next_at : float option;
}
type process = {
  item : item; attempt : attempt; pid : int; error_fd : Unix.file_descr;
  deadline : float;
}

let load_plan path =
  let raw = Yojson.Safe.from_file path in
  let parallelism = integer (field raw "parallelism") in
  if parallelism <= 0 then fail "parallelism deve essere positivo";
  let base = Filename.dirname (absolute path) in
  let jobs = array (field raw "jobs") |> List.map (fun j ->
      let id = text (field j "id") in
      let program = text (field j "program") in
      let cwd = text (field j "cwd") in
      let args = List.map text (array (field j "args")) in
      let dependencies = List.map text (array (field j "dependencies")) in
      let max_attempts = integer (field j "max_attempts") in
      let retry_delay = number (field j "retry_delay_seconds") in
      let timeout = number (field j "timeout_seconds") in
      if id = "" || program = "" || cwd = "" then fail "id, program e cwd non possono essere vuoti";
      List.iter (fun s -> if String.contains s '\000' then fail "Stringa con byte NUL")
        (id :: program :: cwd :: args @ dependencies);
      if max_attempts <= 0 || retry_delay < 0. || timeout <= 0. then
        fail "Limiti non validi per %s" id;
      { id; program; args; cwd = (if Filename.is_relative cwd then Filename.concat base cwd else cwd);
        dependencies; max_attempts; retry_delay; timeout }) in
  let table = Hashtbl.create (List.length jobs) in
  List.iter (fun j ->
      if Hashtbl.mem table j.id then fail "Identificativo duplicato: %s" j.id;
      Hashtbl.add table j.id j) jobs;
  List.iter (fun j -> List.iter (fun dep ->
      if not (Hashtbl.mem table dep) then fail "Dipendenza inesistente: %s -> %s" j.id dep)
      j.dependencies) jobs;
  let colors = Hashtbl.create (List.length jobs) in
  let rec visit id =
    match Hashtbl.find_opt colors id with
    | Some 1 -> fail "Dipendenza ciclica presso %s" id
    | Some 2 -> ()
    | _ ->
        Hashtbl.replace colors id 1;
        List.iter visit (Hashtbl.find table id).dependencies;
        Hashtbl.replace colors id 2
  in
  List.iter (fun j -> visit j.id) jobs;
  raw, parallelism, jobs

let attempt_json a = assoc [
    "number", `Int a.number; "started_at", `Float a.started_at;
    "finished_at", opt (fun t -> `Float t) a.finished_at;
    "stdout", str a.stdout; "stderr", str a.stderr; "result", a.result]
let item_json s = assoc [
    "id", str s.job.id; "status", str s.status;
    "attempts_used", `Int (List.length s.attempts);
    "next_attempt_at", opt (fun t -> `Float t) s.next_at;
    "attempts", `List (List.map attempt_json s.attempts)]
let terminal = function "succeeded" | "failed" | "blocked" -> true | _ -> false
let result kind extras = assoc (("kind", str kind) :: extras)
let hex s =
  let b = Buffer.create (2 * String.length s) in
  String.iter (fun c -> Buffer.add_string b (Printf.sprintf "%02x" (Char.code c))) s;
  Buffer.contents b
let log_name id n suffix =
  Filename.concat "logs" (Printf.sprintf "%s.attempt-%d.%s.log" (hex id) n suffix)

let restore raw jobs snapshot =
  if integer (field snapshot "version") <> 1 then fail "Versione snapshot non supportata";
  if field snapshot "plan" <> raw then fail "Il piano differisce da quello salvato";
  let saved = array (field snapshot "jobs") in
  if List.length saved <> List.length jobs then fail "Snapshot incoerente";
  List.map2 (fun job j ->
      if text (field j "id") <> job.id then fail "Ordine dei lavori nello snapshot incoerente";
      let status = text (field j "status") in
      if not (List.mem status ["pending"; "running"; "retry_wait"; "succeeded"; "failed"; "blocked"]) then
        fail "Stato sconosciuto nello snapshot";
      let attempts = array (field j "attempts") |> List.mapi (fun idx a ->
          let n = integer (field a "number") in
          if n <> idx + 1 then fail "Numerazione tentativi incoerente";
          let stdout = text (field a "stdout") and stderr = text (field a "stderr") in
          if stdout <> log_name job.id n "stdout" || stderr <> log_name job.id n "stderr" then
            fail "Percorso log incoerente";
          { number = n; started_at = number (field a "started_at"); stdout; stderr;
            finished_at = optional number (field a "finished_at"); result = field a "result" }) in
      let used = List.length attempts in
      if used <> integer (field j "attempts_used") || used > job.max_attempts then
        fail "Contatore tentativi incoerente";
      if (status = "running" || status = "retry_wait" || status = "succeeded" || status = "failed") && used = 0 then
        fail "Stato senza tentativi";
      if status = "pending" && used <> 0 then fail "Pending con tentativi consumati";
      let next_at = optional number (field j "next_attempt_at") in
      if (status = "retry_wait") <> Option.is_some next_at then fail "Scadenza retry incoerente";
      { job; status; attempts; next_at }) jobs saved

(* Il diario è anche un WAL: ogni transizione include lo snapshot completo.
   Una riga incompleta non è confermata; il prefisso completo è conservato. *)
let recover state_path events_path =
  let base = Yojson.Safe.from_file state_path in
  let best = ref base in
  let previous = ref None in
  if Sys.file_exists events_path then (
    let data = read_file events_path in
    let len = match String.rindex_opt data '\n' with None -> 0 | Some n -> n + 1 in
    let complete = String.sub data 0 len in
    String.split_on_char '\n' complete |> List.iter (fun line ->
        if line <> "" then (
          let event = Yojson.Safe.from_string line in
          let s = field event "snapshot" in
          let seq = integer (field s "sequence") in
          (match !previous with Some p when seq <> p + 1 -> fail "Diario non contiguo" | _ -> ());
          previous := Some seq;
          if seq > integer (field !best "sequence") then best := s));
    if len <> String.length data then (
      let fd = Unix.openfile events_path [Unix.O_WRONLY; Unix.O_CLOEXEC] 0 in
      Fun.protect ~finally:(fun () -> close fd) (fun () ->
          Unix.ftruncate fd len; Unix.fsync fd)));
  !best

let run ~plan_path ~run_dir ~resume =
  let active : process list ref = ref [] in
  let lock = ref None and journal = ref None in
  let old_int = ref None and old_term = ref None in
  let cleanup () =
    List.iter (fun p -> try Unix.kill p.pid Sys.sigkill with _ -> ()) !active;
    List.iter (fun p ->
        (try ignore (eintr (fun () -> Unix.waitpid [] p.pid)) with _ -> ());
        close p.error_fd) !active;
    active := [];
    Option.iter close !journal;
    Option.iter close !lock;
    Option.iter (fun h -> Sys.set_signal Sys.sigint h) !old_int;
    Option.iter (fun h -> Sys.set_signal Sys.sigterm h) !old_term
  in
  let answer =
    try
      let raw, parallelism, jobs = load_plan plan_path in
      let run_dir = absolute run_dir in
      mkdir run_dir;
      let lock_fd = Unix.openfile (Filename.concat run_dir ".lock")
          [Unix.O_RDWR; Unix.O_CREAT; Unix.O_CLOEXEC] 0o600 in
      lock := Some lock_fd;
      (try Unix.lockf lock_fd Unix.F_TLOCK 0 with _ -> fail "RUN_DIR già in uso");
      let state_path = Filename.concat run_dir "state.json" in
      let events_path = Filename.concat run_dir "events.jsonl" in
      if not resume then (
        let entries = Sys.readdir run_dir |> Array.to_list in
        if List.exists (fun x -> x <> ".lock") entries then
          fail "Per una nuova esecuzione RUN_DIR deve essere vuota");
      let sequence = ref 0 in
      let items =
        if resume then (
          let saved = recover state_path events_path in
          let states = restore raw jobs saved in
          sequence := integer (field saved "sequence");
          atomic_json state_path saved;
          states)
        else List.map (fun job -> {job; status = "pending"; attempts = []; next_at = None}) jobs
      in
      mkdir (Filename.concat run_dir "logs");
      let snapshot () = assoc [
          "version", `Int 1; "sequence", `Int !sequence; "plan", raw;
          "jobs", `List (List.map item_json items)] in
      if not resume then atomic_json state_path (snapshot ());
      let fd = Unix.openfile events_path
          [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_APPEND; Unix.O_CLOEXEC] 0o600 in
      journal := Some fd;
      fsync_dir run_dir;
      let transition s target reason =
        let previous = s.status in
        s.status <- target;
        if target <> "retry_wait" then s.next_at <- None;
        incr sequence;
        let snap = snapshot () in
        let event = assoc [
            "sequence", `Int !sequence; "job_id", str s.job.id;
            "previous_state", str previous; "new_state", str target;
            "attempt", `Int (List.length s.attempts); "timestamp", `Float (now ());
            "reason", str reason; "snapshot", snap] in
        write_all fd (Yojson.Safe.to_string event ^ "\n");
        Unix.fsync fd;
        atomic_json state_path snap
      in
      let failed_attempt s a outcome reason =
        let t = now () in
        a.finished_at <- Some t;
        a.result <- outcome;
        if List.length s.attempts < s.job.max_attempts then (
          s.next_at <- Some (t +. s.job.retry_delay);
          transition s "retry_wait" reason)
        else transition s "failed" reason
      in
      let by_id = Hashtbl.create (List.length items) in
      List.iter (fun s -> Hashtbl.add by_id s.job.id s) items;
      let rec propagate () =
        let changed = ref false in
        List.iter (fun s ->
            if s.status = "pending" || s.status = "retry_wait" then
              match List.find_opt (fun id ->
                  let status = (Hashtbl.find by_id id).status in
                  status = "failed" || status = "blocked") s.job.dependencies with
              | None -> ()
              | Some id ->
                  changed := true;
                  transition s "blocked" ("dependency_unavailable:" ^ id)) items;
        if !changed then propagate ()
      in
      let cancelled = ref false in
      old_int := Some (Sys.signal Sys.sigint (Sys.Signal_handle (fun _ -> cancelled := true)));
      old_term := Some (Sys.signal Sys.sigterm (Sys.Signal_handle (fun _ -> cancelled := true)));
      if resume then List.iter (fun s ->
          if s.status = "running" then (
            let a = List.hd (List.rev s.attempts) in
            failed_attempt s a (result "interrupted" []) "interrupted_on_resume")) items;
      propagate ();
      let start s =
        let n = List.length s.attempts + 1 in
        let a = {number = n; started_at = now ();
                 stdout = log_name s.job.id n "stdout";
                 stderr = log_name s.job.id n "stderr";
                 finished_at = None; result = `Null} in
        s.attempts <- s.attempts @ [a];
        transition s "running" "attempt_start";
        let opened = ref [] in
        let tracked fd = opened := fd :: !opened; fd in
        let spawn =
          try
            let out_fd = tracked (Unix.openfile (Filename.concat run_dir a.stdout)
                [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL; Unix.O_CLOEXEC] 0o600) in
            let err_fd = tracked (Unix.openfile (Filename.concat run_dir a.stderr)
                [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL; Unix.O_CLOEXEC] 0o600) in
            let input_fd = tracked (Unix.openfile "/dev/null" [Unix.O_RDONLY; Unix.O_CLOEXEC] 0) in
            let rd, wr = Unix.pipe ~cloexec:true () in
            ignore (tracked rd); ignore (tracked wr);
            let pid = Unix.fork () in
            if pid = 0 then (
              close rd;
              (try
                 Unix.dup2 input_fd Unix.stdin;
                 Unix.dup2 out_fd Unix.stdout;
                 Unix.dup2 err_fd Unix.stderr;
                 List.iter (fun f -> if f <> wr && f <> Unix.stdin && f <> Unix.stdout && f <> Unix.stderr then close f) !opened;
                 Unix.chdir s.job.cwd;
                 Unix.execvp s.job.program (Array.of_list (s.job.program :: s.job.args))
               with exn ->
                 let msg = Printexc.to_string exn in
                 let msg = String.sub msg 0 (min 2048 (String.length msg)) in
                 (try write_all wr msg with _ -> ());
                 Unix._exit 127));
            List.iter (fun f -> if f <> rd then close f) !opened;
            opened := [];
            Ok {item = s; attempt = a; pid; error_fd = rd;
                deadline = a.started_at +. s.job.timeout}
          with exn ->
            List.iter close !opened;
            Error (Printexc.to_string exn)
        in
        match spawn with
        | Ok p -> active := !active @ [p]
        | Error message ->
            failed_attempt s a (result "start_error" ["message", str message]) "start_error"
      in
      let read_start_error p =
        let bytes = Bytes.create 4096 in
        Fun.protect ~finally:(fun () -> close p.error_fd) (fun () ->
            let n = eintr (fun () -> Unix.read p.error_fd bytes 0 4096) in
            Bytes.sub_string bytes 0 n)
      in
      let reap p timed_out status =
        active := List.filter (fun other -> other.pid <> p.pid) !active;
        let startup_error = read_start_error p in
        let outcome, reason, success =
          if timed_out then result "timeout" [], "timeout", false
          else if startup_error <> "" then
            result "start_error" ["message", str startup_error], "start_error", false
          else match status with
            | Unix.WEXITED 0 -> result "exit" ["exit_code", `Int 0], "exit_0", true
            | Unix.WEXITED code -> result "exit" ["exit_code", `Int code], "nonzero_exit", false
            | Unix.WSIGNALED signal -> result "signal" ["signal", `Int signal], "signal", false
            | Unix.WSTOPPED signal -> result "signal" ["signal", `Int signal], "stopped", false
        in
        if success then (
          p.attempt.finished_at <- Some (now ());
          p.attempt.result <- outcome;
          transition p.item "succeeded" reason)
        else failed_attempt p.item p.attempt outcome reason
      in
      let poll () =
        List.iter (fun p ->
            let pid, status = eintr (fun () -> Unix.waitpid [Unix.WNOHANG] p.pid) in
            if pid <> 0 then reap p false status
            else if now () >= p.deadline then (
              (try Unix.kill p.pid Sys.sigkill with Unix.Unix_error (Unix.ESRCH, _, _) -> ());
              let _, status = eintr (fun () -> Unix.waitpid [] p.pid) in
              reap p true status)) !active
      in
      let ready s =
        (s.status = "pending" ||
         (s.status = "retry_wait" && Option.get s.next_at <= now ())) &&
        List.for_all (fun id -> (Hashtbl.find by_id id).status = "succeeded") s.job.dependencies
      in
      while not (List.for_all (fun s -> terminal s.status) items) do
        if !cancelled then fail "Esecuzione interrotta; usare --resume";
        poll ();
        propagate ();
        List.iter (fun s ->
            if !cancelled then fail "Esecuzione interrotta; usare --resume";
            if List.length !active < parallelism && ready s then (
              start s;
              propagate ())) items;
        if not (List.for_all (fun s -> terminal s.status) items) then (
          let delay = ref 0.05 in
          let t = now () in
          List.iter (fun s -> match s.next_at with
              | Some deadline when deadline > t -> delay := min !delay (deadline -. t)
              | _ -> ()) items;
          (try ignore (Unix.select [] [] [] !delay)
           with Unix.Unix_error (Unix.EINTR, _, _) -> ()))
      done;
      let success = List.for_all (fun s -> s.status = "succeeded") items in
      (if success then 0 else 1), assoc [
        "success", `Bool success;
        "status", str (if success then "succeeded" else "failed");
        "jobs", `List (List.map item_json items)]
    with exn ->
      1, assoc ["success", `Bool false; "status", str "error";
                "error", str (Printexc.to_string exn)]
  in
  cleanup ();
  let code, report = answer in
  print_endline (Yojson.Safe.to_string report);
  code
