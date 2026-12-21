open Lwt.Infix

type command = { executable : string; args : string list }
type phase = Initial | Preparation | Trial | Switching | Main | Rollback | Finished
type outcome = Published | Candidate_rejected | Restored | Restore_failed
type event = { phase : phase; message : string }
type config = {
  current : string; active_pid : int; candidate : string;
  prepare : command; start : command; check : command;
  main_port : int; trial_port : int; check_interval : float;
  check_timeout : float; stop_timeout : float; log_dir : string;
}
type report = { outcome : outcome; current_target : string option;
                active_pid : int option; events : event list }

type child = { process : Lwt_process.process_none; pid : int; label : string;
               stdout_path : string; stderr_path : string }

let publish cfg =
  let events = ref [] and phase = ref Initial and serial = ref 0 in
  let emit message = events := { phase = !phase; message } :: !events in
  let enter p message = phase := p; emit message in
  let describe_status = function
    | Unix.WEXITED n -> Printf.sprintf "exit %d" n
    | Unix.WSIGNALED n -> Printf.sprintf "signal %d" n
    | Unix.WSTOPPED n -> Printf.sprintf "stopped %d" n
  in
  let absolute p = if Filename.is_relative p then Filename.concat (Sys.getcwd ()) p else p in
  let current = absolute cfg.current in
  let candidate = absolute cfg.candidate in
  let observed () = try Some (Unix.readlink current) with _ -> None in
  let finish outcome active_pid =
    enter Finished "Publication operation finished";
    { outcome; current_target = observed (); active_pid; events = List.rev !events }
  in
  let alive pid =
    try Unix.kill pid 0; true with Unix.Unix_error (Unix.EPERM, _, _) -> true | _ -> false
  in
  let log_path label stream =
    incr serial;
    Filename.concat cfg.log_dir
      (Printf.sprintf "%d-%06d-%s.%s" (Unix.getpid ()) !serial label stream)
  in
  let spawn ?cwd label cmd extra =
    let out = log_path label "stdout" and err = log_path label "stderr" in
    let flags = [Unix.O_WRONLY; Unix.O_CREAT; Unix.O_EXCL] in
    let fdout = Unix.openfile out flags 0o600 in
    try
      let fderr = Unix.openfile err flags 0o600 in
      (try
         let argv = Array.of_list (cmd.executable :: cmd.args @ extra) in
         let process = Lwt_process.open_process_none ?cwd
             ~stdout:(`FD_copy fdout) ~stderr:(`FD_copy fderr)
             (cmd.executable, argv) in
         Unix.close fdout; Unix.close fderr;
         emit (Printf.sprintf "Started %s pid=%d stdout=%s stderr=%s" label process#pid out err);
         { process; pid = process#pid; label; stdout_path = out; stderr_path = err }
       with ex -> Unix.close fderr; raise ex)
    with ex -> (try Unix.close fdout with _ -> ()); raise ex
  in
  let wait_child child =
    child.process#status >|= fun status ->
    emit (Printf.sprintf "%s pid=%d terminated: %s; stdout=%s stderr=%s"
            child.label child.pid (describe_status status) child.stdout_path child.stderr_path);
    status
  in
  let signal pid sig_ =
    try Unix.kill pid sig_ with Unix.Unix_error (Unix.ESRCH, _, _) -> ()
  in
  let terminate_child child =
    emit (Printf.sprintf "Stopping %s pid=%d with SIGTERM" child.label child.pid);
    signal child.pid Sys.sigterm;
    let status = wait_child child in
    Lwt.choose [ (status >|= fun s -> `Exited s);
                 (Lwt_unix.sleep cfg.stop_timeout >|= fun () -> `Timeout) ] >>= function
    | `Exited _ -> Lwt.return_unit
    | `Timeout ->
        emit (Printf.sprintf "Killing %s pid=%d with SIGKILL" child.label child.pid);
        signal child.pid Sys.sigkill;
        status >|= fun _ -> ()
  in
  (* The initially supplied process need not be our child. Poll kill(0), and
     reap it when it is a child. A zombie child is no longer an active service. *)
  let initial_alive () =
    try match Unix.waitpid [Unix.WNOHANG] cfg.active_pid with
      | 0, _ -> alive cfg.active_pid
      | _, status -> emit ("Previous instance terminated: " ^ describe_status status); false
    with Unix.Unix_error (Unix.ECHILD, _, _) -> alive cfg.active_pid
  in
  let stop_initial () =
    emit (Printf.sprintf "Stopping previous instance pid=%d with SIGTERM" cfg.active_pid);
    signal cfg.active_pid Sys.sigterm;
    let deadline = Unix.gettimeofday () +. cfg.stop_timeout in
    let rec poll killed =
      if not (initial_alive ()) then (emit "Previous instance stopped"; Lwt.return_true)
      else if Unix.gettimeofday () >= deadline && not killed then (
        emit "Killing previous instance with SIGKILL";
        signal cfg.active_pid Sys.sigkill;
        Lwt_unix.sleep 0.05 >>= fun () -> poll true)
      else if killed && Unix.gettimeofday () >= deadline +. 2. then (
        emit "Could not confirm previous instance termination"; Lwt.return_false)
      else Lwt_unix.sleep 0.05 >>= fun () -> poll killed
    in poll false
  in
  let atomic_link target =
    let rec create n =
      let tmp = Printf.sprintf "%s.release-switch-%d-%d" current (Unix.getpid ()) n in
      try Unix.symlink target tmp; tmp with
      | Unix.Unix_error (Unix.EEXIST, _, _) -> create (n + 1)
    in
    let tmp = create 0 in
    try Unix.rename tmp current with ex -> (try Unix.unlink tmp with _ -> ()); raise ex
  in
  let ready child port =
    let deadline = Unix.gettimeofday () +. cfg.check_timeout in
    let service_status = child.process#status in
    let rec loop () =
      let remaining = deadline -. Unix.gettimeofday () in
      if remaining <= 0. then (emit "Readiness deadline expired"; Lwt.return_false)
      else match Lwt.state service_status with
        | Lwt.Return s -> emit ("Service exited before readiness: " ^ describe_status s); Lwt.return_false
        | Lwt.Fail ex -> emit ("Service wait failed: " ^ Printexc.to_string ex); Lwt.return_false
        | Lwt.Sleep ->
          Lwt.catch
            (fun () ->
              let probe = spawn "check" cfg.check [string_of_int port] in
              let probe_status = wait_child probe in
              let remaining = max 0. (deadline -. Unix.gettimeofday ()) in
              Lwt.choose [ (probe_status >|= fun s -> `Probe s);
                           (service_status >|= fun s -> `Service s);
                           (Lwt_unix.sleep remaining >|= fun () -> `Deadline) ] >>= function
              | `Service s ->
                  emit ("Service exited before readiness: " ^ describe_status s);
                  terminate_child probe >|= fun () -> false
              | `Deadline ->
                  emit "Readiness deadline expired during check";
                  terminate_child probe >|= fun () -> false
              | `Probe status ->
                  (match Lwt.state service_status, status with
                   | Lwt.Sleep, Unix.WEXITED 0 when Unix.gettimeofday () <= deadline ->
                       emit (Printf.sprintf "Readiness succeeded on port %d" port); Lwt.return_true
                   | (Lwt.Return s), _ ->
                       emit ("Service exited before readiness: " ^ describe_status s); Lwt.return_false
                   | Lwt.Fail ex, _ -> emit (Printexc.to_string ex); Lwt.return_false
                   | _ ->
                       emit ("Readiness check failed: " ^ describe_status status);
                       let delay = min cfg.check_interval (max 0. (deadline -. Unix.gettimeofday ())) in
                       Lwt.choose [ (Lwt_unix.sleep delay >|= fun () -> `Retry);
                                    (service_status >|= fun s -> `Service s) ] >>= function
                       | `Retry -> loop ()
                       | `Service s -> emit ("Service exited before readiness: " ^ describe_status s); Lwt.return_false))
            (fun ex ->
              emit ("Check could not start: " ^ Printexc.to_string ex);
              let delay = min cfg.check_interval (max 0. (deadline -. Unix.gettimeofday ())) in
              Lwt_unix.sleep delay >>= loop)
    in loop ()
  in
  let previous = ref None and trial = ref None and main = ref None in
  let active = ref (Some cfg.active_pid) and switched = ref false and stopped = ref false in
  let cleanup r = match !r with
    | None -> Lwt.return_unit
    | Some c -> r := None; terminate_child c
  in
  let rollback () =
    enter Rollback "Restoring previous release";
    cleanup main >>= fun () -> active := None;
    Lwt.catch
      (fun () ->
        let target = Option.get !previous in
        atomic_link target; switched := false;
        emit ("Restored current -> " ^ target);
        let resolved = if Filename.is_relative target then Filename.concat (Filename.dirname current) target else target in
        let c = spawn "rollback" cfg.start [resolved; string_of_int cfg.main_port] in
        main := Some c; active := Some c.pid;
        ready c cfg.main_port >>= fun ok ->
        if ok then Lwt.return (finish Restored !active)
        else cleanup main >|= fun () -> active := None; finish Restore_failed None)
      (fun ex -> emit ("Rollback failed: " ^ Printexc.to_string ex);
        cleanup main >|= fun () -> active := None; finish Restore_failed None)
  in
  let operation () =
    if cfg.check_interval <= 0. || cfg.check_timeout <= 0. || cfg.stop_timeout < 0. then
      invalid_arg "timeouts must be positive (stop timeout may be zero)";
    if cfg.main_port = cfg.trial_port then invalid_arg "ports must differ";
    let target = Unix.readlink current in
    previous := Some target;
    emit ("Recorded previous release: " ^ target);
    enter Preparation "Preparing candidate";
    let prep = spawn ~cwd:candidate "prepare" cfg.prepare [] in
    wait_child prep >>= function
    | Unix.WEXITED 0 ->
        enter Trial "Starting candidate trial";
        let c = spawn "trial" cfg.start [candidate; string_of_int cfg.trial_port] in
        trial := Some c;
        ready c cfg.trial_port >>= fun ok ->
        cleanup trial >>= fun () ->
        if not ok then Lwt.return (finish Candidate_rejected !active)
        else (
          enter Switching "Stopping previous instance and switching current";
          stop_initial () >>= fun stopped_ok ->
          if not stopped_ok then Lwt.return (finish Candidate_rejected (if initial_alive () then !active else None))
          else (
            stopped := true; active := None;
            atomic_link candidate; switched := true;
            emit ("Updated current -> " ^ candidate);
            enter Main "Starting candidate on main port";
            let c = spawn "main" cfg.start [candidate; string_of_int cfg.main_port] in
            main := Some c; active := Some c.pid;
            ready c cfg.main_port >>= fun ok ->
            if ok then Lwt.return (finish Published !active) else rollback ()))
    | status ->
        emit ("Preparation rejected: " ^ describe_status status);
        Lwt.return (finish Candidate_rejected !active)
  in
  Lwt.catch operation (fun ex ->
    emit ("Operation failed: " ^ Printexc.to_string ex);
    cleanup trial >>= fun () ->
    if !stopped || !switched then rollback ()
    else Lwt.return (finish Candidate_rejected (if alive cfg.active_pid then !active else None)))
