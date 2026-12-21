open Bus_scheduler

let show_event = function
  | Started (id, t) -> Printf.printf "%Ld: started %s\n" t id
  | Completed (id, t) -> Printf.printf "%Ld: completed %s\n" t id
  | Expired (id, t) -> Printf.printf "%Ld: expired %s\n" t id
  | Cancelled (id, t) -> Printf.printf "%Ld: cancelled %s\n" t id

let run state cmd =
  match step state cmd with
  | Error _ -> failwith "invalid example command"
  | Ok (next, output) ->
      List.iter show_event output.events;
      Option.iter (Printf.printf "cancellation succeeded: %b\n") output.cancelled;
      next

let () =
  let s = create () in
  let s = run s (Submit (0L, { id = "long"; priority = 2; release = 0L; duration = 10L; deadline = 20L })) in
  let s = run s (Submit (0L, { id = "urgent"; priority = 1; release = 1L; duration = 3L; deadline = 5L })) in
  let s = run s (Submit (0L, { id = "cancel-me"; priority = 2; release = 4L; duration = 2L; deadline = 20L })) in
  let s = run s (Cancel (1L, "cancel-me")) in
  let s = run s (Advance 12L) in
  let view = snapshot s in
  Printf.printf "time %Ld; waiting %d; bus %s\n" view.time (List.length view.waiting)
    (match view.bus with Free -> "free" | Busy -> "busy")
