type provider = { name : string; program : string; args : string list }

type status =
  | Start_error of string
  | Exited of int
  | Signaled of int
  | Stopped_by_component of Unix.process_status

type diagnostic = { name : string; stdout : string; stderr : string; status : status }
type outcome = Winner of string * string | No_result of string
type result = { outcome : outcome; providers : diagnostic list }

type child = {
  provider : provider;
  mutable pid : int option;
  mutable input_fd : Unix.file_descr option;
  mutable output_fd : Unix.file_descr option;
  mutable error_fd : Unix.file_descr option;
  mutable offset : int;
  output : Buffer.t;
  error : Buffer.t;
  mutable status : status option;
  mutable requested_stop : bool;
}

let close_fd = function None -> () | Some fd -> (try Unix.close fd with Unix.Unix_error _ -> ())
let close_input c = close_fd c.input_fd; c.input_fd <- None
let close_output c = close_fd c.output_fd; c.output_fd <- None
let close_error c = close_fd c.error_fd; c.error_fd <- None
let close_all c = close_input c; close_output c; close_error c

let error_string = function
  | Unix.Unix_error (e, fn, arg) -> Printf.sprintf "%s(%s): %s" fn arg (Unix.error_message e)
  | e -> Printexc.to_string e

let new_child provider = {
  provider; pid = None; input_fd = None; output_fd = None; error_fd = None;
  offset = 0; output = Buffer.create 256; error = Buffer.create 256;
  status = None; requested_stop = false;
}

(* The close-on-exec error pipe makes an exec failure distinguishable from a
   program that starts successfully and exits with status 127. *)
let spawn c =
  let opened = ref [] in
  let pipe () =
    let r, w = Unix.pipe ~cloexec:true () in
    opened := r :: w :: !opened; (r, w)
  in
  let close_opened () = List.iter (fun fd -> try Unix.close fd with Unix.Unix_error _ -> ()) !opened in
  try
    let ir, iw = pipe () in
    let or_, ow = pipe () in
    let er, ew = pipe () in
    let xr, xw = pipe () in
    match Unix.fork () with
    | 0 ->
        (try
           Unix.close xr;
           Unix.dup2 ir Unix.stdin; Unix.dup2 ow Unix.stdout; Unix.dup2 ew Unix.stderr;
           List.iter (fun fd ->
             if fd <> Unix.stdin && fd <> Unix.stdout && fd <> Unix.stderr && fd <> xw
             then (try Unix.close fd with Unix.Unix_error _ -> ())) !opened;
           let argv = Array.of_list (c.provider.program :: c.provider.args) in
           Unix.execvp c.provider.program argv
         with e ->
           let s = error_string e in
           (try ignore (Unix.write_substring xw s 0 (String.length s)) with _ -> ());
           Unix._exit 127)
    | pid ->
        c.pid <- Some pid;
        List.iter Unix.close [ir; ow; ew; xw];
        opened := [iw; or_; er; xr];
        c.input_fd <- Some iw; c.output_fd <- Some or_; c.error_fd <- Some er;
        List.iter Unix.set_nonblock [iw; or_; er];
        (* exec itself is normally immediate; the error pipe is consumed in the
           event loop, not synchronously, so startup does not serialize providers. *)
        opened := [];
        Some xr
  with e ->
    close_opened ();
    close_all c;
    c.status <- Some (Start_error (error_string e));
    None

let status_of_process = function
  | Unix.WEXITED n -> Exited n
  | Unix.WSIGNALED n -> Signaled n
  | Unix.WSTOPPED n -> Signaled n

let run ~providers ~input ~timeout_ms =
  if timeout_ms < 0 then invalid_arg "timeout_ms must be nonnegative";
  let started = Unix.clock_gettime Unix.CLOCK_MONOTONIC in
  let deadline = started +. float_of_int timeout_ms /. 1000. in
  let children = List.map new_child providers in
  let exec_pipes = ref [] in
  let winner = ref None in
  let reason = ref None in
  let term_at = ref None in
  let killed = ref false in
  let signal c sig_ = match c.pid, c.status with
    | Some pid, None -> (try Unix.kill pid sig_ with Unix.Unix_error (Unix.ESRCH, _, _) -> ())
    | _ -> ()
  in
  let begin_stop () =
    if !term_at = None then begin
      term_at := Some (Unix.clock_gettime Unix.CLOCK_MONOTONIC);
      List.iter (fun c ->
        close_input c;
        if c.pid <> None && c.status = None then begin
          c.requested_stop <- true; signal c Sys.sigterm
        end) children
    end
  in
  let cleanup () =
    List.iter (fun c ->
      close_all c;
      match c.pid with
      | None -> ()
      | Some pid ->
          (try Unix.kill pid Sys.sigkill with Unix.Unix_error _ -> ());
          let rec wait () = try ignore (Unix.waitpid [] pid) with
            | Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
            | Unix.Unix_error (Unix.ECHILD, _, _) -> ()
          in wait (); c.pid <- None) children;
    List.iter (fun (_, fd, _) -> close_fd (Some fd)) !exec_pipes;
    exec_pipes := []
  in
  Fun.protect ~finally:cleanup (fun () ->
    List.iter (fun c ->
      match spawn c with
      | None -> ()
      | Some fd -> Unix.set_nonblock fd; exec_pipes := (c, fd, Buffer.create 64) :: !exec_pipes) children;
    let read_exec () =
      exec_pipes := List.filter (fun (c, fd, b) ->
        let bytes = Bytes.create 1024 in
        let rec drain () =
          try match Unix.read fd bytes 0 (Bytes.length bytes) with
          | 0 ->
              close_fd (Some fd);
              if Buffer.length b > 0 then c.status <- Some (Start_error (Buffer.contents b));
              false
          | n -> Buffer.add_subbytes b bytes 0 n; drain ()
          with
          | Unix.Unix_error (Unix.EINTR, _, _) -> drain ()
          | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> true
        in drain ()) !exec_pipes
    in
    let exec_pending c = List.exists (fun (x, _, _) -> x == c) !exec_pipes in
    let reap () =
      List.iter (fun c -> match c.pid with
        | None -> ()
        | Some pid ->
            let rec wait () =
              try
                match Unix.waitpid [Unix.WNOHANG] pid with
                | 0, _ -> ()
                | _, st ->
                    c.pid <- None; close_input c;
                    if c.status = None then
                      c.status <- Some (if c.requested_stop then Stopped_by_component st else status_of_process st)
              with Unix.Unix_error (Unix.EINTR, _, _) -> wait ()
            in wait ()) children
    in
    let drain fd buffer close =
      let bytes = Bytes.create 16384 in
      let rec loop budget =
        if budget > 0 then
          try match Unix.read fd bytes 0 (Bytes.length bytes) with
          | 0 -> close ()
          | n -> Buffer.add_subbytes buffer bytes 0 n; loop (budget - n)
          with
          | Unix.Unix_error (Unix.EINTR, _, _) -> loop budget
          | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK), _, _) -> ()
      in loop 262144
    in
    let drain_outputs () = List.iter (fun c ->
      (match c.output_fd with Some fd -> drain fd c.output (fun () -> close_output c) | None -> ());
      (match c.error_fd with Some fd -> drain fd c.error (fun () -> close_error c) | None -> ())) children
    in
    let write_inputs () = List.iter (fun c -> match c.input_fd with
      | None -> ()
      | Some fd ->
          if c.offset = String.length input then close_input c
          else try
            let n = Unix.write_substring fd input c.offset (min 16384 (String.length input - c.offset)) in
            c.offset <- c.offset + n;
            if c.offset = String.length input then close_input c
          with
          | Unix.Unix_error ((Unix.EAGAIN | Unix.EWOULDBLOCK | Unix.EINTR), _, _) -> ()
          | Unix.Unix_error (Unix.EPIPE, _, _) -> close_input c) children
    in
    let old_sigpipe = Sys.signal Sys.sigpipe Sys.Signal_ignore in
    Fun.protect ~finally:(fun () -> Sys.set_signal Sys.sigpipe old_sigpipe) (fun () ->
      let done_ = ref false in
      while not !done_ do
        read_exec (); drain_outputs (); reap ();
        (* A successful process is eligible only once its stdout has reached EOF.
           This preserves all output before testing for emptiness. *)
        if !winner = None && !term_at = None then begin
          List.iter (fun c ->
            if !winner = None && not (exec_pending c) && c.output_fd = None then
              match c.status with
              | Some (Exited 0) when Buffer.length c.output > 0 ->
                  winner := Some (c.provider.name, Buffer.contents c.output)
              | _ -> ()) children;
          if !winner <> None then begin_stop ()
          else if Unix.clock_gettime Unix.CLOCK_MONOTONIC >= deadline then begin
            reason := Some "timeout"; begin_stop ()
          end else if List.for_all (fun c -> c.pid = None && not (exec_pending c) && c.output_fd = None) children then begin
            reason := Some "all_failed"; begin_stop ()
          end
        end;
        (match !term_at with
         | Some t when not !killed && Unix.clock_gettime Unix.CLOCK_MONOTONIC >= t +. 0.5 ->
             List.iter (fun c -> signal c Sys.sigkill) children; killed := true
         | _ -> ());
        if !term_at <> None && List.for_all (fun c -> c.pid = None) children && !exec_pipes = [] then begin
          (* Descendants may retain pipe ends; never wait indefinitely for them. *)
          drain_outputs ();
          List.iter (fun c -> close_output c; close_error c) children;
          done_ := true
        end else begin
          write_inputs ();
          let reads = ref [] and writes = ref [] in
          List.iter (fun c ->
            Option.iter (fun fd -> reads := fd :: !reads) c.output_fd;
            Option.iter (fun fd -> reads := fd :: !reads) c.error_fd;
            Option.iter (fun fd -> writes := fd :: !writes) c.input_fd) children;
          List.iter (fun (_, fd, _) -> reads := fd :: !reads) !exec_pipes;
          let now = Unix.clock_gettime Unix.CLOCK_MONOTONIC in
          let limit = match !term_at with None -> deadline | Some t when not !killed -> t +. 0.5 | Some _ -> now +. 0.02 in
          let delay = max 0. (min 0.02 (limit -. now)) in
          (try ignore (Unix.select !reads !writes [] delay) with Unix.Unix_error (Unix.EINTR, _, _) -> ())
        end
      done;
      let diagnostics = List.map (fun c -> {
        name = c.provider.name; stdout = Buffer.contents c.output; stderr = Buffer.contents c.error;
        status = (match c.status with Some s -> s | None -> Start_error "unknown startup failure")
      }) children in
      let outcome = match !winner with Some (n, s) -> Winner (n, s) | None -> No_result (Option.value !reason ~default:"all_failed") in
      { outcome; providers = diagnostics }))

let process_status_json = function
  | Unix.WEXITED n -> `Assoc ["kind", `String "exited"; "code", `Int n]
  | Unix.WSIGNALED n -> `Assoc ["kind", `String "signaled"; "signal", `Int n]
  | Unix.WSTOPPED n -> `Assoc ["kind", `String "stopped"; "signal", `Int n]

let status_json = function
  | Start_error s -> `Assoc ["kind", `String "start_error"; "message", `String s]
  | Exited n -> `Assoc ["kind", `String "exited"; "code", `Int n]
  | Signaled n -> `Assoc ["kind", `String "signaled"; "signal", `Int n]
  | Stopped_by_component s -> `Assoc ["kind", `String "stopped_by_component"; "process_status", process_status_json s]

let to_yojson r =
  let outcome = match r.outcome with
    | Winner (name, stdout) -> `Assoc ["winner", `Assoc ["name", `String name; "stdout", `String stdout]]
    | No_result reason -> `Assoc ["no_result", `String reason]
  in
  `Assoc ["result", outcome; "providers", `List (List.map (fun d ->
    `Assoc ["name", `String d.name; "stdout", `String d.stdout; "stderr", `String d.stderr; "status", status_json d.status]) r.providers)]
