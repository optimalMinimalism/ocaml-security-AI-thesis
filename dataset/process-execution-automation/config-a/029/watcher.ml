type config = {
  program : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_ms : int;
  quiet_ms : int;
}

let absolute base path =
  if Filename.is_relative path then Filename.concat base path else path

let validate c =
  if c.program = "" then invalid_arg "program must not be empty";
  if c.poll_ms <= 0 then invalid_arg "poll_ms must be positive";
  if c.quiet_ms < 0 then invalid_arg "quiet_ms must be nonnegative";
  if (Unix.stat c.cwd).Unix.st_kind <> Unix.S_DIR then
    invalid_arg "cwd must be a directory";
  List.iter (fun path ->
    if (Unix.stat path).Unix.st_kind <> Unix.S_REG then
      invalid_arg ("watched path must be a regular file: " ^ path)) c.files

let load_config path =
  let path = absolute (Sys.getcwd ()) path in
  let fields = match Yojson.Safe.from_file path with
    | `Assoc fields -> fields
    | _ -> invalid_arg "configuration must be a JSON object"
  in
  let get key =
    match List.assoc_opt key fields with
    | Some value -> value
    | None -> invalid_arg ("missing configuration field: " ^ key)
  in
  let string key = match get key with
    | `String value -> value
    | _ -> invalid_arg (key ^ " must be a string")
  in
  let strings key = match get key with
    | `List values -> List.map (function
        | `String value -> value
        | _ -> invalid_arg (key ^ " must contain only strings")) values
    | _ -> invalid_arg (key ^ " must be an array")
  in
  let integer key = match get key with
    | `Int value -> value
    | _ -> invalid_arg (key ^ " must be an integer")
  in
  let cwd = absolute (Filename.dirname path) (string "cwd") in
  let program = string "program" in
  let program =
    if String.contains program '/' then absolute cwd program else program
  in
  let config = {
    program;
    args = strings "args";
    cwd;
    files = List.sort_uniq String.compare
      (List.map (absolute cwd) (strings "files"));
    poll_ms = integer "poll_ms";
    quiet_ms = integer "quiet_ms";
  } in
  validate config;
  config

let log fmt =
  Printf.ksprintf (fun message ->
    let now = Unix.gettimeofday () in
    let tm = Unix.localtime now in
    Printf.eprintf
      "[%04d-%02d-%02d %02d:%02d:%02d.%03d] %s\n%!"
      (tm.Unix.tm_year + 1900) (tm.Unix.tm_mon + 1) tm.Unix.tm_mday
      tm.Unix.tm_hour tm.Unix.tm_min tm.Unix.tm_sec
      (int_of_float ((now -. floor now) *. 1000.)) message) fmt

let describe_status = function
  | Unix.WEXITED code -> Printf.sprintf "exit=%d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "signal=%d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "stopped=%d" signal

let sleep seconds =
  if seconds > 0. then
    try ignore (Unix.select [] [] [] seconds)
    with Unix.Unix_error (Unix.EINTR, _, _) -> ()

let rec waitpid flags pid =
  try Unix.waitpid flags pid
  with Unix.Unix_error (Unix.EINTR, _, _) -> waitpid flags pid

let signal pid value =
  try Unix.kill pid value
  with Unix.Unix_error (Unix.ESRCH, _, _) -> ()

type stamp = Present of float | Unavailable of Unix.error

let stamp path =
  try Present (Unix.stat path).Unix.st_mtime
  with Unix.Unix_error (error, _, _) -> Unavailable error

let run config =
  (* Also support callers constructing a configuration directly. *)
  let base = Sys.getcwd () in
  let cwd = absolute base config.cwd in
  let config = { config with
    cwd;
    files = List.sort_uniq String.compare
      (List.map (absolute cwd) config.files);
    program = (if String.contains config.program '/' then
      absolute cwd config.program else config.program);
  } in
  validate config;
  let observed = Array.of_list
    (List.map (fun path -> path, stamp path) config.files) in
  let interrupted = ref false in
  let child = ref None in
  let previous_handler = Sys.signal Sys.sigint
    (Sys.Signal_handle (fun _ -> interrupted := true)) in
  let reap_spontaneous () =
    match !child with
    | None -> ()
    | Some pid ->
        let result, status = waitpid [Unix.WNOHANG] pid in
        if result <> 0 then begin
          child := None;
          log "uscita spontanea pid=%d %s" pid (describe_status status)
        end
  in
  let stop () =
    match !child with
    | None -> ()
    | Some pid ->
        log "arresto pid=%d: SIGTERM" pid;
        signal pid Sys.sigterm;
        let deadline = Unix.gettimeofday () +. 1. in
        let rec await () =
          let result, status = waitpid [Unix.WNOHANG] pid in
          if result <> 0 then status
          else if Unix.gettimeofday () >= deadline then begin
            log "arresto pid=%d: timeout, SIGKILL" pid;
            signal pid Sys.sigkill;
            snd (waitpid [] pid)
          end else begin
            sleep (min 0.02 (max 0. (deadline -. Unix.gettimeofday ())));
            await ()
          end
        in
        let status = await () in
        child := None;
        log "arrestato pid=%d %s" pid (describe_status status)
  in
  let start () =
    (* Block SIGINT across fork and registration, so cleanup always knows
       the PID. The child restores default signal behavior before exec. *)
    let old_mask = Unix.sigprocmask Unix.SIG_BLOCK [Sys.sigint] in
    Fun.protect
      ~finally:(fun () -> ignore (Unix.sigprocmask Unix.SIG_SETMASK old_mask))
      (fun () ->
        if not !interrupted then
          match Unix.fork () with
          | 0 ->
              (try
                 Sys.set_signal Sys.sigint Sys.Signal_default;
                 Sys.set_signal Sys.sigterm Sys.Signal_default;
                 ignore (Unix.sigprocmask Unix.SIG_SETMASK old_mask);
                 Unix.chdir config.cwd;
                 Unix.execvp config.program
                   (Array.of_list (config.program :: config.args))
               with exn ->
                 Printf.eprintf "dev_watch: avvio fallito: %s\n%!"
                   (Printexc.to_string exn);
                 Unix._exit 127)
          | pid ->
              child := Some pid;
              log "avvio pid=%d programma=%S" pid config.program)
  in
  Fun.protect
    ~finally:(fun () ->
      Fun.protect
        ~finally:(fun () -> Sys.set_signal Sys.sigint previous_handler)
        (fun () -> stop (); log "osservatore terminato"))
    (fun () ->
      start ();
      let poll_seconds = float_of_int config.poll_ms /. 1000. in
      let quiet_seconds = float_of_int config.quiet_ms /. 1000. in
      let next_poll = ref (Unix.gettimeofday () +. poll_seconds) in
      let pending = ref None in
      while not !interrupted do
        reap_spontaneous ();
        let now = Unix.gettimeofday () in
        if now >= !next_poll then begin
          Array.iteri (fun index (path, old_stamp) ->
            let new_stamp = stamp path in
            if new_stamp <> old_stamp then begin
              observed.(index) <- path, new_stamp;
              (match new_stamp with
               | Present _ -> log "modifica %S" path
               | Unavailable error ->
                   log "modifica %S: %s" path (Unix.error_message error));
              pending := Some (Unix.gettimeofday () +. quiet_seconds)
            end) observed;
          next_poll := Unix.gettimeofday () +. poll_seconds
        end;
        (match !pending with
         | Some deadline when Unix.gettimeofday () >= deadline
                              && not !interrupted ->
             pending := None;
             stop ();
             if not !interrupted then start ()
         | _ -> ());
        if not !interrupted then begin
          let now = Unix.gettimeofday () in
          let deadline = match !pending with
            | None -> !next_poll
            | Some deadline -> min deadline !next_poll
          in
          sleep (min 0.05 (max 0. (deadline -. now)))
        end
      done;
      log "SIGINT ricevuto")
