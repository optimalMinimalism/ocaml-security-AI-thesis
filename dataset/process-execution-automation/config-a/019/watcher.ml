type config = {
  program : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_ms : int;
  quiet_ms : int;
}

let load_config path =
  let open Yojson.Basic.Util in
  let json = Yojson.Basic.from_file path in
  let string_list key = json |> member key |> to_list |> List.map to_string in
  let config = {
    program = json |> member "program" |> to_string;
    args = string_list "args";
    cwd = json |> member "cwd" |> to_string;
    files = string_list "files";
    poll_ms = json |> member "poll_ms" |> to_int;
    quiet_ms = json |> member "quiet_ms" |> to_int;
  } in
  if config.poll_ms <= 0 || config.quiet_ms < 0 then
    invalid_arg "poll_ms deve essere positivo e quiet_ms non negativo";
  config

let log message =
  let t = Unix.gettimeofday () in
  let tm = Unix.localtime t in
  Printf.eprintf "[%04d-%02d-%02d %02d:%02d:%02d.%03d] %s\n%!"
    (tm.Unix.tm_year + 1900) (tm.Unix.tm_mon + 1) tm.Unix.tm_mday
    tm.Unix.tm_hour tm.Unix.tm_min tm.Unix.tm_sec
    (int_of_float (mod_float t 1.0 *. 1000.0)) message

let status_string = function
  | Unix.WEXITED n -> Printf.sprintf "codice %d" n
  | Unix.WSIGNALED n -> Printf.sprintf "segnale %d" n
  | Unix.WSTOPPED n -> Printf.sprintf "sospeso dal segnale %d" n

let rec waitpid flags pid =
  try Unix.waitpid flags pid with
  | Unix.Unix_error (Unix.EINTR, _, _) -> waitpid flags pid

let sleep seconds =
  try ignore (Unix.select [] [] [] (max 0.0 seconds)) with
  | Unix.Unix_error (Unix.EINTR, _, _) -> ()

let run config =
  let interrupted = ref false in
  let previous_handler = Sys.signal Sys.sigint (Sys.Signal_handle (fun _ -> interrupted := true)) in
  let child = ref None in
  let stop () =
    match !child with
    | None -> ()
    | Some pid ->
        log (Printf.sprintf "Arresto server (pid %d)" pid);
        (try Unix.kill pid Sys.sigterm with Unix.Unix_error (Unix.ESRCH, _, _) -> ());
        let deadline = Unix.gettimeofday () +. 1.0 in
        let rec await () =
          let result, status = waitpid [Unix.WNOHANG] pid in
          if result <> 0 then status
          else if Unix.gettimeofday () >= deadline then begin
            (try Unix.kill pid Sys.sigkill with Unix.Unix_error (Unix.ESRCH, _, _) -> ());
            snd (waitpid [] pid)
          end else begin
            sleep (min 0.05 (deadline -. Unix.gettimeofday ()));
            await ()
          end
        in
        let status = await () in
        child := None;
        log (Printf.sprintf "Server arrestato (pid %d, %s)" pid (status_string status))
  in
  let start () =
    if not !interrupted then begin
      match Unix.fork () with
      | 0 ->
          (try
             Sys.set_signal Sys.sigint Sys.Signal_default;
             Unix.chdir config.cwd;
             Unix.execvp config.program (Array.of_list (config.program :: config.args))
           with exn ->
             Printf.eprintf "Impossibile avviare il server: %s\n%!" (Printexc.to_string exn);
             Unix._exit 127)
      | pid -> child := Some pid; log (Printf.sprintf "Avvio server (pid %d)" pid)
    end
  in
  let check_child () =
    match !child with
    | None -> ()
    | Some pid ->
        let result, status = waitpid [Unix.WNOHANG] pid in
        if result <> 0 then begin
          child := None;
          log (Printf.sprintf "Uscita spontanea del server (pid %d, %s)" pid (status_string status))
        end
  in
  let stat path =
    try Some (Unix.stat path).Unix.st_mtime with
    | Unix.Unix_error ((Unix.ENOENT | Unix.ENOTDIR), _, _) -> None
  in
  let files = List.map (fun path ->
    let full = if Filename.is_relative path then Filename.concat config.cwd path else path in
    match stat full with
    | None -> invalid_arg ("File osservato inesistente: " ^ full)
    | Some mtime -> (full, ref (Some mtime))) config.files
  in
  let cleanup () = stop (); Sys.set_signal Sys.sigint previous_handler in
  Fun.protect ~finally:cleanup (fun () ->
    start ();
    let pending = ref None in
    let poll = float config.poll_ms /. 1000.0 in
    let quiet = float config.quiet_ms /. 1000.0 in
    while not !interrupted do
      sleep poll;
      if not !interrupted then begin
        check_child ();
        let now = Unix.gettimeofday () in
        List.iter (fun (path, last) ->
          let current = stat path in
          if current <> !last then begin
            last := current;
            pending := Some now;
            log ("Modifica: " ^ path)
          end) files;
        match !pending with
        | Some changed when now -. changed >= quiet ->
            pending := None;
            stop ();
            start ()
        | _ -> ()
      end
    done)
