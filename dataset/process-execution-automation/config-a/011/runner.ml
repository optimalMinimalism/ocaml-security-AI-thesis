open Yojson.Safe.Util

let fail s = failwith s
let now = Unix.gettimeofday
let str s = `String s
let number f = `Float f
let nullable f = function None -> `Null | Some x -> f x
let field j k = member k j
let strings j = j |> to_list |> List.map to_string
let positive name n = if n <= 0 then fail (name ^ " must be positive"); n
let seconds name positive j =
  let x = match j with `Int n -> float_of_int n | `Float f -> f | _ -> fail (name ^ " must be numeric") in
  if not (Float.is_finite x) || (if positive then x <= 0. else x < 0.) then fail ("invalid " ^ name);
  x

type job = { id:string; program:string; args:string list; cwd:string;
             deps:string list; limit:int; delay:float; timeout:float }
type attempt = { n:int; started:float; mutable ended:float option;
                 mutable result:Yojson.Safe.t option }
type state = { job:job; mutable status:string; mutable count:int;
               mutable ready:float option; mutable attempts:attempt list }
type active = { state:state; pid:int; deadline:float }

let load_plan path =
  let raw = Yojson.Safe.from_file path in
  let parallelism = positive "parallelism" (field raw "parallelism" |> to_int) in
  let jobs = field raw "jobs" |> to_list |> List.map (fun j ->
    let id = field j "id" |> to_string in
    if id = "" then fail "empty job id";
    { id; program=field j "program" |> to_string;
      args=strings (field j "args"); cwd=field j "cwd" |> to_string;
      deps=strings (field j "dependencies");
      limit=positive "max_attempts" (field j "max_attempts" |> to_int);
      delay=seconds "retry_delay_seconds" false (field j "retry_delay_seconds");
      timeout=seconds "timeout_seconds" true (field j "timeout_seconds") }) in
  let table = Hashtbl.create 32 in
  List.iter (fun j -> if Hashtbl.mem table j.id then fail ("duplicate id: " ^ j.id); Hashtbl.add table j.id j) jobs;
  List.iter (fun j -> List.iter (fun d -> if not (Hashtbl.mem table d) then fail ("unknown dependency: " ^ d)) j.deps) jobs;
  let colors = Hashtbl.create 32 in
  let rec visit id =
    match Hashtbl.find_opt colors id with
    | Some 1 -> fail ("dependency cycle at " ^ id)
    | Some 2 -> ()
    | _ -> Hashtbl.replace colors id 1;
           List.iter visit (Hashtbl.find table id).deps;
           Hashtbl.replace colors id 2 in
  List.iter (fun j -> visit j.id) jobs;
  raw, parallelism, jobs

let attempt_json a = `Assoc ["attempt", `Int a.n; "started_at", number a.started;
  "ended_at", nullable number a.ended; "result", nullable Fun.id a.result]
let state_json s = `Assoc ["id", str s.job.id; "state", str s.status;
  "attempts_consumed", `Int s.count; "next_attempt_at", nullable number s.ready;
  "attempts", `List (List.map attempt_json s.attempts)]
let terminal s = List.mem s.status ["succeeded"; "failed"; "blocked"]
let success states = List.for_all (fun s -> s.status = "succeeded") states
let report states = `Assoc ["success", `Bool (success states);
  "state", str (if success states then "succeeded" else "failed");
  "jobs", `List (List.map state_json states)]
let output j = Yojson.Safe.to_channel stdout j; output_char stdout '\n'; flush stdout
let write_all fd text =
  let b = Bytes.of_string text in
  let rec loop pos = if pos < Bytes.length b then
    let n = Unix.write fd b pos (Bytes.length b - pos) in
    if n = 0 then fail "short write" else loop (pos+n) in
  loop 0
let protect_close fd f = Fun.protect ~finally:(fun () -> Unix.close fd) f
let atomic_json path json =
  let temp = path ^ ".tmp" in
  let fd = Unix.openfile temp [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC; Unix.O_CLOEXEC] 0o600 in
  protect_close fd (fun () -> write_all fd (Yojson.Safe.to_string json ^ "\n"); Unix.fsync fd);
  Unix.rename temp path
let token id =
  let b = Buffer.create (2 * String.length id) in
  String.iter (fun c -> Buffer.add_string b (Printf.sprintf "%02x" (Char.code c))) id;
  Buffer.contents b
let log_path dir s n stream =
  Filename.concat dir (Printf.sprintf "%s.attempt-%d.%s.log" (token s.job.id) n stream)
let opt_float = function `Null -> None | j -> Some (to_number j)
let restore states snapshot =
  let saved = field snapshot "jobs" |> to_list in
  if List.length saved <> List.length states then fail "invalid snapshot job count";
  List.iter2 (fun s j ->
    if to_string (field j "id") <> s.job.id then fail "snapshot job mismatch";
    s.status <- field j "state" |> to_string;
    if not (List.mem s.status ["pending";"running";"retry_wait";"succeeded";"failed";"blocked"]) then fail "invalid saved state";
    s.count <- field j "attempts_consumed" |> to_int;
    s.ready <- opt_float (field j "next_attempt_at");
    s.attempts <- field j "attempts" |> to_list |> List.map (fun a ->
      { n=field a "attempt" |> to_int; started=field a "started_at" |> to_number;
        ended=opt_float (field a "ended_at");
        result=(match field a "result" with `Null -> None | x -> Some x) });
    if s.count < 0 || s.count > s.job.limit || List.length s.attempts <> s.count then fail "invalid saved attempts";
    List.iteri (fun i a -> if a.n <> i+1 then fail "invalid attempt numbering") s.attempts;
    if s.status = "retry_wait" && s.ready = None then fail "missing retry time"
  ) states saved

let execute ~plan_path ~run_dir ~resume =
  let raw, parallelism, jobs = load_plan plan_path in
  let run_dir = if Filename.is_relative run_dir then Filename.concat (Sys.getcwd ()) run_dir else run_dir in
  let states = List.map (fun job -> {job; status="pending"; count=0; ready=None; attempts=[]}) jobs in
  let snapshot_path = Filename.concat run_dir "state.json" in
  if resume then (
    let saved = Yojson.Safe.from_file snapshot_path in
    if field saved "version" <> `Int 1 || field saved "plan" <> raw then fail "snapshot plan/version mismatch";
    restore states saved
  ) else (
    if Sys.file_exists run_dir then (
      if not (Sys.is_directory run_dir) || Array.length (Sys.readdir run_dir) <> 0 then fail "fresh RUN_DIR must be empty"
    ) else Unix.mkdir run_dir 0o700
  );
  let journal = Unix.openfile (Filename.concat run_dir "events.jsonl")
    [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_APPEND; Unix.O_CLOEXEC] 0o600 in
  let active = ref [] in
  let save () = atomic_json snapshot_path (`Assoc ["version", `Int 1; "plan", raw;
    "jobs", `List (List.map state_json states)]) in
  let transition s dest reason =
    let previous = s.status in
    s.status <- dest;
    let event = `Assoc ["job_id", str s.job.id; "previous_state", str previous;
      "new_state", str dest; "attempt", `Int s.count; "timestamp", number (now ()); "reason", str reason] in
    write_all journal (Yojson.Safe.to_string event ^ "\n"); Unix.fsync journal; save () in
  let finish s result reason =
    let a = List.hd (List.rev s.attempts) in
    a.ended <- Some (now ()); a.result <- Some result;
    if field result "kind" = str "exit" && field result "code" = `Int 0 then (
      s.ready <- None; transition s "succeeded" reason
    ) else if s.count < s.job.limit then (
      s.ready <- Some (now () +. s.job.delay); transition s "retry_wait" reason
    ) else (s.ready <- None; transition s "failed" reason) in
  let wait pid =
    let rec loop () = try snd (Unix.waitpid [] pid) with Unix.Unix_error (Unix.EINTR,_,_) -> loop () in loop () in
  let launch s =
    s.count <- s.count + 1; s.ready <- None;
    let started = now () in
    s.attempts <- s.attempts @ [{n=s.count; started; ended=None; result=None}];
    transition s "running" "attempt started";
    let out_fd = ref None and err_fd = ref None and pipe_r = ref None and pipe_w = ref None in
    let close r = match !r with None -> () | Some fd -> r := None; Unix.close fd in
    let cleanup () = List.iter close [out_fd;err_fd;pipe_r;pipe_w] in
    try
      let open_log stream = Unix.openfile (log_path run_dir s s.count stream)
        [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL; Unix.O_CLOEXEC] 0o600 in
      out_fd := Some (open_log "stdout"); err_fd := Some (open_log "stderr");
      let r,w = Unix.pipe ~cloexec:true () in pipe_r := Some r; pipe_w := Some w;
      match Unix.fork () with
      | 0 ->
          (try
             Unix.close r;
             let input = Unix.openfile "/dev/null" [Unix.O_RDONLY] 0 in
             Unix.dup2 input Unix.stdin; Unix.close input;
             Unix.dup2 (Option.get !out_fd) Unix.stdout;
             Unix.dup2 (Option.get !err_fd) Unix.stderr;
             Unix.chdir s.job.cwd;
             Unix.execvp s.job.program (Array.of_list (s.job.program :: s.job.args))
           with exn ->
             (try write_all w (Printexc.to_string exn) with _ -> ());
             Unix._exit 127)
      | pid ->
          active := {state=s; pid; deadline=started +. s.job.timeout} :: !active;
          close pipe_w; close out_fd; close err_fd;
          let b = Bytes.create 4096 in
          let rec read () = try Unix.read r b 0 4096 with Unix.Unix_error (Unix.EINTR,_,_) -> read () in
          let n = read () in close pipe_r;
          if n > 0 then (
            ignore (wait pid);
            active := List.filter (fun a -> a.pid <> pid) !active;
            let message = Bytes.sub_string b 0 n in
            finish s (`Assoc ["kind", str "launch_error"; "message", str message]) message
          )
    with exn ->
      cleanup ();
      (* If a child exists, let the outer cleanup reap it before reporting a fatal error. *)
      if List.exists (fun a -> a.state == s) !active then raise exn;
      finish s (`Assoc ["kind", str "launch_error"; "message", str (Printexc.to_string exn)]) "launch error"
  in
  let cleanup_children () =
    List.iter (fun a -> try Unix.kill a.pid Sys.sigkill with Unix.Unix_error (Unix.ESRCH,_,_) -> ()) !active;
    List.iter (fun a -> try ignore (wait a.pid) with _ -> ()) !active in
  Fun.protect ~finally:(fun () -> cleanup_children (); Unix.close journal) (fun () ->
    if not resume then save ();
    List.iter (fun s -> if s.status = "running" then
      finish s (`Assoc ["kind", str "interrupted"]) "interrupted before resume") states;
    let by_id = Hashtbl.create 32 in
    List.iter (fun s -> Hashtbl.add by_id s.job.id s) states;
    let rec propagate () =
      let changed = ref false in
      List.iter (fun s -> if not (terminal s) && s.status <> "running" &&
        List.exists (fun id -> List.mem (Hashtbl.find by_id id).status ["failed";"blocked"]) s.job.deps then (
          s.ready <- None; transition s "blocked" "dependency failed or blocked"; changed := true)) states;
      if !changed then propagate () in
    let rec loop () =
      let remaining = ref [] in
      List.iter (fun a ->
        let pid, status = Unix.waitpid [Unix.WNOHANG] a.pid in
        if pid <> 0 then (
          let result, reason = match status with
            | Unix.WEXITED n -> `Assoc ["kind",str "exit";"code",`Int n], "process exited"
            | Unix.WSIGNALED n -> `Assoc ["kind",str "signal";"signal",`Int n], "process signalled"
            | Unix.WSTOPPED n -> `Assoc ["kind",str "signal";"signal",`Int n], "process stopped" in
          finish a.state result reason
        ) else if now () >= a.deadline then (
          (try Unix.kill a.pid Sys.sigkill with Unix.Unix_error (Unix.ESRCH,_,_) -> ());
          ignore (wait a.pid);
          finish a.state (`Assoc ["kind",str "timeout"]) "timeout"
        ) else remaining := a :: !remaining
      ) !active;
      active := List.rev !remaining;
      propagate ();
      List.iter (fun s ->
        if List.length !active < parallelism &&
           (s.status = "pending" || (s.status = "retry_wait" && Option.get s.ready <= now ())) &&
           List.for_all (fun id -> (Hashtbl.find by_id id).status = "succeeded") s.job.deps
        then launch s
      ) states;
      if not (List.for_all terminal states) then (
        ignore (Unix.select [] [] [] 0.02); loop ()) in
    loop ();
    output (report states);
    if success states then 0 else 1)

let run ~plan_path ~run_dir ~resume =
  try execute ~plan_path ~run_dir ~resume with exn ->
    output (`Assoc ["success", `Bool false; "state", str "error"; "error", str (Printexc.to_string exn)]);
    1
