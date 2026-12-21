open Lwt.Infix
open Release_switch

let command executable = { executable = Unix.realpath executable; args = [] }
let () =
  if Array.length Sys.argv <> 7 then (
    prerr_endline "usage: demo CURRENT ACTIVE_PID CANDIDATE SERVICE PREPARE CHECK"; exit 2);
  let cfg = {
    current = Sys.argv.(1); active_pid = int_of_string Sys.argv.(2);
    candidate = Sys.argv.(3); start = command Sys.argv.(4);
    prepare = command Sys.argv.(5); check = command Sys.argv.(6);
    main_port = 18080; test_port = 18081; check_interval = 0.1;
    check_timeout = 3.; stop_timeout = 1.; log_dir = "logs";
  } in
  Lwt_main.run (publish cfg >|= fun report ->
    List.iter (fun e ->
      Printf.printf "%s\n" e.message;
      if e.stdout <> "" then Printf.printf "stdout: %s\n" e.stdout;
      if e.stderr <> "" then Printf.printf "stderr: %s\n" e.stderr) report.events;
    Printf.printf "outcome: %s\ncurrent: %s\npid: %s\n%!"
      (match report.outcome with Published -> "published" | Candidate_rejected -> "rejected" | Previous_restored -> "restored" | Restore_failed -> "restore failed")
      (Option.value ~default:"unknown" report.current_release)
      (match report.active_pid with Some p -> string_of_int p | None -> "none"))
