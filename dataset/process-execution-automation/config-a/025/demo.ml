open Timed_runner

let show_status = function
  | Skipped -> "skipped"
  | Start_error message -> "start error: " ^ message
  | Finished (Unix.WEXITED n) -> Printf.sprintf "exited %d" n
  | Finished (Unix.WSIGNALED n) -> Printf.sprintf "signaled %d" n
  | Finished (Unix.WSTOPPED n) -> Printf.sprintf "stopped %d" n

let show_time = function None -> "-" | Some t -> Printf.sprintf "%.3f" t

let () =
  let now = Unix.gettimeofday () in
  let jobs = [
    { id = "slow"; scheduled_at = now; executable = "/bin/sleep";
      args = ["2"]; policy = Run_late };
    { id = "expired"; scheduled_at = now +. 0.1; executable = "/bin/echo";
      args = ["This job should be skipped"]; policy = Skip_after 0.2 };
    { id = "late"; scheduled_at = now +. 0.2; executable = "/bin/echo";
      args = ["Running late"]; policy = Run_late };
  ] in
  List.iter (fun entry ->
    Printf.printf "%s planned=%.3f decided=%.3f started=%s finished=%s delay=%.3f %s\n%!"
      entry.job.id entry.job.scheduled_at entry.decided_at
      (show_time entry.started_at) (show_time entry.finished_at)
      entry.lateness (show_status entry.outcome)) (run jobs)
