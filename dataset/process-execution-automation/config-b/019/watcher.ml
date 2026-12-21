type config = {
  program : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_ms : int;
  quiet_ms : int;
}

let config_of_file path =
  let open Yojson.Basic.Util in
  let json = Yojson.Basic.from_file path in
  let string key = json |> member key |> to_string in
  let strings key = json |> member key |> to_list |> List.map to_string in
  let integer key = json |> member key |> to_int in
  let config = {
    program = string "program";
    args = strings "args";
    cwd = string "cwd";
    files = strings "files";
    poll_ms = integer "poll_ms";
    quiet_ms = integer "quiet_ms";
  } in
  if config.program = "" then invalid_arg "program must not be empty";
  if config.poll_ms <= 0 then invalid_arg "poll_ms must be positive";
  if config.quiet_ms < 0 then invalid_arg "quiet_ms must not be negative";
  config

let log fmt =
  Printf.ksprintf (fun message ->
    let now = Unix.gettimeofday () in
    let tm = Unix.localtime now in
    let ms = int_of_float ((now -. floor now) *. 1000.) in
    Printf.eprintf "[%04d-%02d-%02d %02d:%02d:%02d.%03d] %s\n%!"
      (tm.Unix.tm_year + 1900) (tm.Unix.tm_mon + 1) tm.Unix.tm_mday
      tm.Unix.tm_hour tm.Unix.tm_min tm.Unix.tm_sec ms message
  ) fmt

let rec waitpid flags pid =
  try Unix.waitpid flags pid with
  | Unix.Unix_error (Unix.EINTR, _, _) -> waitpid flags pid

let sleep seconds =
  if seconds > 0. then
    try ignore (Unix.select [] [] [] seconds) with
    | Unix.Unix_error (Unix.EINTR, _, _) -> ()

let describe_status = function
  | Unix.WEXITED n -> Printf.sprintf "exit code %d" n
  | Unix.WSIGNALED n -> Printf.sprintf "signal %d" n
  | Unix.WSTOPPED n -> Printf.sprintf "stopped by signal %d" n

let fingerprint path =
  try
    let s = Unix.stat path in
    Some (s.Unix.st_mtime, s.Unix.st_size, s.Unix.st_ino, s.Unix.st_dev)
  with
  | Unix.Unix_error ((Unix.ENOENT | Unix.ENOTDIR), _, _) -> None

let send pid signal =
  try Unix.kill pid signal with
  | Unix.Unix_error (Unix.ESRCH, _, _) -> ()

let stop pid =
  log "Stopping server (pid %d)" pid;
  send pid Sys.sigterm;
  let deadline = Unix.gettimeofday () +. 1.0 in
  let rec await () =
    match waitpid [Unix.WNOHANG] pid with
    | 0, _ ->
        let remaining = deadline -. Unix.gettimeofday () in
        if remaining <= 0. then begin
          log "Server did not stop within one second; sending SIGKILL (pid %d)" pid;
          send pid Sys.sigkill;
          snd (waitpid [] pid)
        end else begin
          sleep (min 0.05 remaining);
          await ()
        end
    | _, status -> status
  in
  let status = await () in
  log "Server stopped (pid %d, %s)" pid (describe_status status)

let start config =
  match Unix.fork () with
  | 0 ->
      (try
         Sys.set_signal Sys.sigint Sys.Signal_default;
         Sys.set_signal Sys.sigterm Sys.Signal_default;
         Unix.chdir config.cwd;
         Unix.execvp config.program (Array.of_list (config.program :: config.args))
       with exn ->
         Printf.eprintf "Cannot start server: %s\n%!" (Printexc.to_string exn);
         Unix._exit 127)
  | pid ->
      log "Started server (pid %d)" pid;
      pid

let run config =
  if config.poll_ms <= 0 || config.quiet_ms < 0 then
    invalid_arg "invalid polling or quiet interval";
  let paths = List.map (fun path ->
    if Filename.is_relative path then Filename.concat config.cwd path else path
  ) config.files in
  let states = List.map (fun path ->
    let state = fingerprint path in
    if state = None then invalid_arg ("watched file does not exist: " ^ path);
    (path, ref state)
  ) paths in
  let interrupted = ref false in
  let previous_handler = Sys.signal Sys.sigint (Sys.Signal_handle (fun _ -> interrupted := true)) in
  let child = ref None in
  let cleanup () =
    (match !child with
     | None -> ()
     | Some pid -> child := None; stop pid);
    Sys.set_signal Sys.sigint previous_handler
  in
  Fun.protect ~finally:cleanup (fun () ->
    child := Some (start config);
    let last_change = ref None in
    let poll_seconds = float_of_int config.poll_ms /. 1000. in
    let quiet_seconds = float_of_int config.quiet_ms /. 1000. in
    while not !interrupted do
      (match !child with
       | None -> ()
       | Some pid ->
           (match waitpid [Unix.WNOHANG] pid with
            | 0, _ -> ()
            | _, status ->
                child := None;
                log "Server exited spontaneously (pid %d, %s)" pid (describe_status status)));
      let changed = ref false in
      List.iter (fun (path, previous) ->
        let current = fingerprint path in
        if current <> !previous then begin
          previous := current;
          changed := true;
          log "File changed: %s" path
        end
      ) states;
      let now = Unix.gettimeofday () in
      if !changed then last_change := Some now;
      (match !last_change with
       | Some time when now -. time >= quiet_seconds && not !interrupted ->
           last_change := None;
           (match !child with
            | None -> ()
            | Some pid -> child := None; stop pid);
           if not !interrupted then child := Some (start config)
       | _ -> ());
      if not !interrupted then begin
        let delay = match !last_change with
          | None -> poll_seconds
          | Some time -> min poll_seconds (max 0. (time +. quiet_seconds -. Unix.gettimeofday ()))
        in
        sleep delay
      end
    done;
    log "SIGINT received; shutting down"
  )
