open Bus_scheduler

let print_event = function
  | Started (id, t) -> Printf.printf "%Ld: started %s\n" t id
  | Completed (id, t) -> Printf.printf "%Ld: completed %s\n" t id
  | Expired (id, t) -> Printf.printf "%Ld: expired %s\n" t id
  | Cancelled (id, t) -> Printf.printf "%Ld: cancelled %s\n" t id

let run state command =
  match step state command with
  | Error _ -> failwith "invalid example command"
  | Ok outcome ->
      List.iter print_event outcome.events;
      Option.iter (Printf.printf "cancellation succeeded: %b\n") outcome.cancelled

let () =
  let state = create () in
  run state (Submit (0L, { id = "long"; priority = 1; release = 0L; duration = 10L; deadline = 20L }));
  run state (Submit (0L, { id = "urgent"; priority = 0; release = 1L; duration = 3L; deadline = 5L }));
  run state (Submit (0L, { id = "cancel-me"; priority = 1; release = 2L; duration = 1L; deadline = 20L }));
  run state (Cancel (2L, "cancel-me"));
  run state (Advance 10L)
