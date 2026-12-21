open Release_switch

let absolute p = if Filename.is_relative p then Filename.concat (Sys.getcwd ()) p else p
let command executable = { executable = absolute executable; args = [] }
let phase = function Initial -> "initial" | Preparation -> "preparation" | Trial -> "trial" | Switching -> "switching" | Main -> "main" | Rollback -> "rollback" | Finished -> "finished"
let outcome = function Published -> "published" | Candidate_rejected -> "candidate rejected" | Restored -> "restored" | Restore_failed -> "restore failed"
let () =
  if Array.length Sys.argv <> 9 then (
    prerr_endline "demo CURRENT ACTIVE_PID CANDIDATE PREPARE SERVICE CHECK MAIN_PORT TRIAL_PORT"; exit 2);
  let cfg = {
    current = Sys.argv.(1); active_pid = int_of_string Sys.argv.(2); candidate = Sys.argv.(3);
    prepare = command Sys.argv.(4); start = command Sys.argv.(5); check = command Sys.argv.(6);
    main_port = int_of_string Sys.argv.(7); trial_port = int_of_string Sys.argv.(8);
    check_interval = 0.1; check_timeout = 2.; stop_timeout = 1.; log_dir = absolute "logs";
  } in
  let r = Lwt_main.run (publish cfg) in
  List.iter (fun e -> Printf.printf "[%s] %s\n" (phase e.phase) e.message) r.events;
  Printf.printf "result=%s current=%s active_pid=%s\n%!" (outcome r.outcome)
    (Option.value ~default:"<unavailable>" r.current_target)
    (match r.active_pid with None -> "none" | Some p -> string_of_int p)
