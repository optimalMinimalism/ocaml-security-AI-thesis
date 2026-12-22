type provider = { name : string; program : string; args : string list }
type final_status =
  | Start_error of string
  | Natural of Unix.process_status
  | Stopped of { reason : string; status : Unix.process_status; sigkill_sent : bool }
type diagnostic = {
  name : string; stdout : string; stderr : string; status : final_status;
}
type outcome = Winner of { name : string; stdout : string } | No_result of string
type result = { outcome : outcome; providers : diagnostic list }

external now : unit -> float = "first_result_monotonic"

type child = {
  spec : provider;
  pid : int;
  mutable stdin_fd : Unix.file_descr option;
  mutable stdout_fd : Unix.file_descr option;
  mutable stderr_fd : Unix.file_descr option;
  mutable written : int;
  out : Buffer.t;
  err : Buffer.t;
  mutable status : Unix.process_status option;
  mutable stop_reason : string option;
  mutable killed : bool;
}

type entry = Failed of provider * string | Running of child

let close fd = try Unix.close fd with Unix.Unix_error _ -> ()
let close_input c = Option.iter close c.stdin_fd; c.stdin_fd <- None
let close_output c = Option.iter close c.stdout_fd; c.stdout_fd <- None
let close_error c = Option.iter close c.stderr_fd; c.stderr_fd <- None

let spawn (spec : provider) =
  let allocated = ref [] in
  let pipe () =
    let a, b = Unix.pipe ~cloexec:true () in
    allocated := a :: b :: !allocated;
    a, b
  in
  try
    let ir, iw = pipe () in
    let or_, ow = pipe () in
    let er, ew = pipe () in
    Unix.set_nonblock iw;
    Unix.set_nonblock or_;
    Unix.set_nonblock er;
    let argv = Array.of_list (spec.program :: spec.args) in
    let pid = Unix.create_process spec.program argv ir ow ew in
    close ir; close ow; close ew;
    Running {
      spec; pid; stdin_fd = Some iw; stdout_fd = Some or_;
      stderr_fd = Some er; written = 0; out = Buffer.create 256;
      err = Buffer.create 256; status = None; stop_reason = None; killed = false;
    }
  with exn ->
    List.iter close !allocated;
    Failed (spec, Printexc.to_string exn)

(* Each pass is bounded so that continuous output cannot starve the deadline
   or the other suppliers. After waitpid, all remaining direct-child output
   is already in the pipes and can be drained without this bound. *)
let drain scratch c is_stdout unlimited =
  let fd = if is_stdout then c.stdout_fd else c.stderr_fd in
  let buffer = if is_stdout then c.out else c.err in
  let finish () = if is_stdout then close_output c else close_error c in
  match fd with
  | None -> ()
  | Some fd ->
      let rec loop budget =
        if unlimited || budget > 0 then
          try
            let n = Unix.read fd scratch 0 (Bytes.length scratch) in
            if n = 0 then finish ()
            else (Buffer.add_subbytes buffer scratch 0 n; loop (budget - 1))
          with
          | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ()
          | Unix.Unix_error (Unix.EINTR, _, _) -> loop budget
          | Unix.Unix_error (e, _, _) ->
              Buffer.add_string c.err ("\nread: " ^ Unix.error_message e ^ "\n");
              finish ()
      in
      loop 16

let rec wait_nonblock pid =
  try Unix.waitpid [Unix.WNOHANG] pid
  with Unix.Unix_error (Unix.EINTR, _, _) -> wait_nonblock pid

let refresh scratch c =
  if c.status = None then (
    let pid, status = wait_nonblock c.pid in
    if pid <> 0 then (
      c.status <- Some status;
      close_input c;
      drain scratch c true true;
      drain scratch c false true;
      close_output c;
      close_error c))

let alive c = c.status = None
let signal c number =
  try Unix.kill c.pid number
  with Unix.Unix_error (Unix.ESRCH, _, _) -> ()

let run ~timeout_ms ~input specs =
  if timeout_ms < 0 then invalid_arg "timeout_ms must be nonnegative";
  let previous_sigpipe = Sys.signal Sys.sigpipe Sys.Signal_ignore in
  Fun.protect
    ~finally:(fun () -> ignore (Sys.signal Sys.sigpipe previous_sigpipe))
    (fun () ->
      let started = now () in
      let deadline = started +. float_of_int timeout_ms /. 1000. in
      let entries = List.map spawn specs in
      let children = List.filter_map (function Running c -> Some c | _ -> None) entries in
      let scratch = Bytes.create 16384 in
      let emergency_cleanup () =
        List.iter (fun c ->
          if alive c then (try signal c Sys.sigkill with _ -> ())) children;
        List.iter (fun c ->
          if alive c then (
            let rec reap () =
              try let _, s = Unix.waitpid [] c.pid in c.status <- Some s
              with Unix.Unix_error (Unix.EINTR, _, _) -> reap ()
            in
            (try reap () with _ -> ()));
          close_input c; close_output c; close_error c) children
      in
      try
        let chosen = ref None in
        let stop_deadline = ref 0. in
        let begin_stop outcome reason =
          chosen := Some outcome;
          stop_deadline := now () +. 0.5;
          List.iter (fun c ->
            if alive c then (
              c.stop_reason <- Some reason;
              close_input c;
              signal c Sys.sigterm)) children
        in
        let rec loop () =
          List.iter (refresh scratch) children;
          let active = List.filter alive children in
          let timestamp = now () in
          (match !chosen with
           | None ->
               if timestamp >= deadline then
                 begin_stop (No_result "timeout") "timeout"
               else (
                 let winner = List.find_opt (fun c ->
                   c.status = Some (Unix.WEXITED 0) && Buffer.length c.out > 0)
                   children in
                 match winner with
                 | Some c -> begin_stop
                     (Winner { name = c.spec.name; stdout = Buffer.contents c.out })
                     "winner_selected"
                 | None when active = [] -> chosen := Some (No_result "all_failed")
                 | None -> ())
           | Some _ -> ());
          if active <> [] then (
            if !chosen <> None && now () >= !stop_deadline then
              List.iter (fun c ->
                if alive c && not c.killed then (
                  c.killed <- true; signal c Sys.sigkill)) active;
            List.iter (fun c ->
              if c.written = String.length input then close_input c) active;
            let readers = List.concat_map (fun c ->
              List.filter_map Fun.id [c.stdout_fd; c.stderr_fd]) active in
            let writers = List.filter_map (fun c -> c.stdin_fd) active in
            let boundary = match !chosen with
              | None -> deadline
              | Some _ -> if now () < !stop_deadline then !stop_deadline else now () +. 0.01
            in
            let delay = max 0. (min 0.01 (boundary -. now ())) in
            let readable, writable, _ =
              try Unix.select readers writers [] delay
              with Unix.Unix_error (Unix.EINTR, _, _) -> [], [], []
            in
            List.iter (fun c ->
              (match c.stdout_fd with
               | Some fd when List.mem fd readable -> drain scratch c true false
               | _ -> ());
              (match c.stderr_fd with
               | Some fd when List.mem fd readable -> drain scratch c false false
               | _ -> ());
              match c.stdin_fd with
              | Some fd when List.mem fd writable ->
                  (try
                     let count = min 16384 (String.length input - c.written) in
                     let n = Unix.write_substring fd input c.written count in
                     c.written <- c.written + n;
                     if c.written = String.length input then close_input c
                   with
                   | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ()
                   | Unix.Unix_error (Unix.EPIPE, _, _) -> close_input c
                   | Unix.Unix_error (e, _, _) ->
                       Buffer.add_string c.err ("\nwrite: " ^ Unix.error_message e ^ "\n");
                       close_input c)
              | _ -> ()) active;
            loop ())
        in
        loop ();
        let providers = List.map (function
          | Failed (spec, error) ->
              { name = spec.name; stdout = ""; stderr = ""; status = Start_error error }
          | Running c ->
              let exit = Option.get c.status in
              let status = match c.stop_reason with
                | None -> Natural exit
                | Some reason -> Stopped { reason; status = exit; sigkill_sent = c.killed }
              in
              { name = c.spec.name; stdout = Buffer.contents c.out;
                stderr = Buffer.contents c.err; status }) entries
        in
        { outcome = Option.get !chosen; providers }
      with exn -> emergency_cleanup (); raise exn)

let providers_of_json json =
  let fail () = invalid_arg "expected an array of {name, program, args: string array}" in
  let string = function `String s -> s | _ -> fail () in
  let provider = function
    | `Assoc fields ->
        let field key = match List.assoc_opt key fields with Some v -> v | None -> fail () in
        let args = match field "args" with `List xs -> List.map string xs | _ -> fail () in
        let name = string (field "name") in
        let program = string (field "program") in
        if name = "" || program = "" then fail ();
        { name; program; args }
    | _ -> fail ()
  in
  match json with `List xs -> List.map provider xs | _ -> fail ()

let process_json = function
  | Unix.WEXITED code -> `Assoc ["kind", `String "exited"; "code", `Int code]
  | Unix.WSIGNALED signal -> `Assoc ["kind", `String "signaled"; "signal", `Int signal]
  | Unix.WSTOPPED signal -> `Assoc ["kind", `String "stopped"; "signal", `Int signal]

let status_json = function
  | Start_error message -> `Assoc ["kind", `String "start_error"; "message", `String message]
  | Natural status -> `Assoc ["kind", `String "natural"; "process", process_json status]
  | Stopped { reason; status; sigkill_sent } -> `Assoc [
      "kind", `String "component_stop"; "reason", `String reason;
      "sigkill_sent", `Bool sigkill_sent; "process", process_json status]

let to_json result =
  let outcome = match result.outcome with
    | Winner { name; stdout } -> `Assoc [
        "kind", `String "winner"; "name", `String name; "stdout", `String stdout]
    | No_result reason -> `Assoc ["kind", `String "no_result"; "reason", `String reason]
  in
  `Assoc ["outcome", outcome; "providers", `List (List.map (fun (d : diagnostic) ->
    `Assoc ["name", `String d.name; "stdout", `String d.stdout;
            "stderr", `String d.stderr; "status", status_json d.status]) result.providers)]
