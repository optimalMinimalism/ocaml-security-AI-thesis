open Lwt.Infix

type command = { executable : string; args : string list }
type config = {
  current : string; active_pid : int; candidate : string;
  prepare : command; start : command; check : command;
  main_port : int; test_port : int; check_interval : float;
  check_timeout : float; stop_timeout : float; log_dir : string;
}
type phase = Preparation | Test | Activation | Rollback | Finished
type event = { phase : phase; message : string; stdout : string; stderr : string }
type outcome = Published | Candidate_rejected | Previous_restored | Restore_failed
type report = { outcome : outcome; current_release : string option; active_pid : int option; events : event list }

type child = { process : Lwt_process.process_none; out_path : string; err_path : string }

let text path =
  try
    let ch = open_in_bin path in
    Fun.protect ~finally:(fun () -> close_in_noerr ch)
      (fun () -> really_input_string ch (in_channel_length ch))
  with _ -> ""

let status_string = function
  | Unix.WEXITED n -> Printf.sprintf "exit %d" n
  | Unix.WSIGNALED n -> Printf.sprintf "signal %d" n
  | Unix.WSTOPPED n -> Printf.sprintf "stopped %d" n

let alive pid =
  try Unix.kill pid 0; true with Unix.Unix_error (Unix.ESRCH, _, _) -> false

let resolved_link path =
  let target = Unix.readlink path in
  let target = if Filename.is_relative target then Filename.concat (Filename.dirname path) target else target in
  Unix.realpath target

let publish cfg =
  let events = ref [] in
  let record ?(stdout="") ?(stderr="") phase message =
    events := { phase; message; stdout; stderr } :: !events
  in
  let observed_current () = try Some (resolved_link cfg.current) with _ -> None in
  let finish outcome active_pid =
    record Finished (match outcome with Published -> "published" | Candidate_rejected -> "candidate rejected" | Previous_restored -> "previous release restored" | Restore_failed -> "restore failed");
    Lwt.return { outcome; current_release = observed_current (); active_pid; events = List.rev !events }
  in
  let ensure_dir path =
    if not (Sys.file_exists path) then Unix.mkdir path 0o700;
    if not (Sys.is_directory path) then failwith (path ^ " is not a directory")
  in
  let spawn phase label ?cwd command extra =
    let out_path, out_ch = Filename.open_temp_file ~temp_dir:cfg.log_dir (label ^ "-out-") ".log" in
    close_out out_ch;
    let err_path, err_ch = Filename.open_temp_file ~temp_dir:cfg.log_dir (label ^ "-err-") ".log" in
    close_out err_ch;
    let out_fd = Unix.openfile out_path [Unix.O_WRONLY; Unix.O_APPEND] 0o600 in
    let err_fd = Unix.openfile err_path [Unix.O_WRONLY; Unix.O_APPEND] 0o600 in
    Fun.protect ~finally:(fun () -> Unix.close out_fd; Unix.close err_fd) (fun () ->
      let argv = Array.of_list (command.executable :: command.args @ extra) in
      let process = Lwt_process.open_process_none ?cwd ~stdout:(`FD_copy out_fd) ~stderr:(`FD_copy err_fd) (command.executable, argv) in
      record phase (Printf.sprintf "%s started pid=%d stdout=%s stderr=%s" label process#pid out_path err_path);
      { process; out_path; err_path })
  in
  let log_child phase label child status =
    record ~stdout:(text child.out_path) ~stderr:(text child.err_path) phase
      (Printf.sprintf "%s %s; stdout=%s stderr=%s" label (status_string status) child.out_path child.err_path)
  in
  let signal pid sig_ = try Unix.kill pid sig_ with Unix.Unix_error (Unix.ESRCH, _, _) -> () in
  let stop_child phase label child =
    if Lwt.is_sleeping child.process#status then (record phase (label ^ " SIGTERM"); signal child.process#pid Sys.sigterm);
    Lwt.choose [ (child.process#status >|= fun s -> Some s); (Lwt_unix.sleep cfg.stop_timeout >|= fun () -> None) ] >>= function
    | Some s -> log_child phase label child s; Lwt.return_unit
    | None ->
        record phase (label ^ " SIGKILL"); signal child.process#pid Sys.sigkill;
        child.process#status >|= fun s -> log_child phase label child s
  in
  let stop_external phase pid =
    let rec wait_until deadline =
      (try ignore (Unix.waitpid [Unix.WNOHANG] pid) with Unix.Unix_error (Unix.ECHILD, _, _) -> ());
      if not (alive pid) then Lwt.return_true
      else if Unix.gettimeofday () >= deadline then Lwt.return_false
      else Lwt_unix.sleep 0.05 >>= fun () -> wait_until deadline
    in
    record phase (Printf.sprintf "active pid=%d SIGTERM" pid);
    signal pid Sys.sigterm;
    wait_until (Unix.gettimeofday () +. cfg.stop_timeout) >>= fun stopped ->
    if stopped then (record phase "active instance terminated"; Lwt.return_unit)
    else (
      record phase (Printf.sprintf "active pid=%d SIGKILL" pid);
      signal pid Sys.sigkill;
      wait_until (Unix.gettimeofday () +. cfg.stop_timeout) >>= fun stopped ->
      if stopped then (record phase "active instance terminated"; Lwt.return_unit)
      else Lwt.fail_with "active instance did not terminate")
  in
  let verify phase service port =
    let deadline = Unix.gettimeofday () +. cfg.check_timeout in
    let rec loop () =
      let remaining = deadline -. Unix.gettimeofday () in
      if remaining <= 0. then (record phase "verification deadline reached"; Lwt.return_false)
      else if not (Lwt.is_sleeping service.process#status) then (record phase "service exited before readiness"; Lwt.return_false)
      else
        Lwt.catch (fun () ->
          let probe = spawn phase "check" cfg.check [string_of_int port] in
          Lwt.choose [
            (probe.process#status >|= fun s -> `Probe s);
            (service.process#status >|= fun s -> `Service s);
            (Lwt_unix.sleep remaining >|= fun () -> `Timeout)
          ] >>= function
          | `Probe s ->
              log_child phase "check" probe s;
              if s = Unix.WEXITED 0 && Lwt.is_sleeping service.process#status then (record phase "service ready"; Lwt.return_true)
              else pause ()
          | `Service _ -> stop_child phase "check" probe >>= fun () -> record phase "service exited before readiness"; Lwt.return_false
          | `Timeout -> stop_child phase "check" probe >>= fun () -> record phase "verification deadline reached"; Lwt.return_false)
          (fun ex -> record phase ("check failed to start: " ^ Printexc.to_string ex); pause ())
    and pause () =
      let remaining = deadline -. Unix.gettimeofday () in
      if remaining <= 0. then loop ()
      else Lwt.choose [ (Lwt_unix.sleep (min cfg.check_interval remaining) >|= fun () -> ()); (service.process#status >|= fun _ -> ()) ] >>= loop
    in loop ()
  in
  let switch target =
    let dir = Filename.dirname cfg.current in
    let tmp, ch = Filename.open_temp_file ~temp_dir:dir ".release-switch-" ".link" in
    close_out ch; Unix.unlink tmp;
    Fun.protect ~finally:(fun () -> try Unix.unlink tmp with _ -> ()) (fun () -> Unix.symlink target tmp; Unix.rename tmp cfg.current)
  in
  let run () =
    if cfg.check_interval <= 0. || cfg.check_timeout <= 0. || cfg.stop_timeout <= 0. then invalid_arg "timeouts and interval must be positive";
    if cfg.main_port = cfg.test_port then invalid_arg "ports must differ";
    ensure_dir cfg.log_dir;
    let previous = resolved_link cfg.current in
    let candidate = Unix.realpath cfg.candidate in
    record Preparation ("previous release: " ^ previous);
    let rollback () =
      record Rollback "restoring previous release";
      Lwt.catch (fun () ->
        switch previous;
        record Rollback ("current -> " ^ previous);
        let old = spawn Rollback "previous" cfg.start [previous; string_of_int cfg.main_port] in
        verify Rollback old cfg.main_port >>= fun ready ->
        if ready then finish Previous_restored (Some old.process#pid)
        else stop_child Rollback "previous" old >>= fun () -> finish Restore_failed None)
        (fun ex -> record Rollback (Printexc.to_string ex); finish Restore_failed None)
    in
    Lwt.catch (fun () ->
      let prep = spawn Preparation "prepare" ~cwd:candidate cfg.prepare [] in
      prep.process#status >>= fun s ->
      log_child Preparation "prepare" prep s;
      if s <> Unix.WEXITED 0 then finish Candidate_rejected (if alive cfg.active_pid then Some cfg.active_pid else None)
      else Lwt.catch (fun () ->
        let test = spawn Test "test" cfg.start [candidate; string_of_int cfg.test_port] in
        verify Test test cfg.test_port >>= fun ready ->
        stop_child Test "test" test >>= fun () ->
        if not ready then finish Candidate_rejected (if alive cfg.active_pid then Some cfg.active_pid else None)
        else
          Lwt.catch (fun () ->
            stop_external Activation cfg.active_pid >>= fun () ->
            switch candidate;
            record Activation ("current -> " ^ candidate);
            let main = spawn Activation "main" cfg.start [candidate; string_of_int cfg.main_port] in
            verify Activation main cfg.main_port >>= fun ok ->
            if ok then finish Published (Some main.process#pid)
            else stop_child Activation "main" main >>= rollback)
            (fun ex ->
              record Activation (Printexc.to_string ex);
              if alive cfg.active_pid then finish Candidate_rejected (Some cfg.active_pid) else rollback ()))
        (fun ex -> record Test (Printexc.to_string ex); finish Candidate_rejected (if alive cfg.active_pid then Some cfg.active_pid else None)))
      (fun ex -> record Preparation (Printexc.to_string ex); finish Candidate_rejected (if alive cfg.active_pid then Some cfg.active_pid else None))
  in
  Lwt.catch run (fun ex -> record Preparation (Printexc.to_string ex); finish Candidate_rejected (try if alive cfg.active_pid then Some cfg.active_pid else None with _ -> None))
