open Timed_runner

let string_of_status = function
  | Unix.WEXITED code -> Printf.sprintf "exit %d" code
  | Unix.WSIGNALED signal -> Printf.sprintf "signal %d" signal
  | Unix.WSTOPPED signal -> Printf.sprintf "stopped %d" signal

let string_of_outcome = function
  | Finished status -> string_of_status status
  | Skipped -> "saltata"
  | Start_error message -> "errore di avvio: " ^ message

let string_of_time = function
  | None -> "-"
  | Some time -> Printf.sprintf "%.3f" time

let () =
  let now = Unix.gettimeofday () in
  let jobs = [
    { id = "lunga"; scheduled_at = now; executable = "/bin/sleep";
      args = ["2"]; policy = Run_late };
    { id = "scaduta"; scheduled_at = now +. 0.1; executable = "/bin/echo";
      args = ["Questa riga non dovrebbe apparire"]; policy = Skip_after 0.1 };
    { id = "finale"; scheduled_at = now +. 0.2; executable = "/bin/echo";
      args = ["Esecuzione finale"]; policy = Run_late };
  ] in
  let entries = run jobs in
  List.iter (fun entry ->
    Printf.printf "%s pianificata=%.3f decisione=%.3f ritardo=%.3f inizio=%s fine=%s stato=%s\n"
      entry.job.id entry.job.scheduled_at entry.decided_at entry.delay
      (string_of_time entry.started_at) (string_of_time entry.ended_at)
      (string_of_outcome entry.outcome)
  ) entries
