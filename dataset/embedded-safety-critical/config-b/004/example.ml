open Bus_scheduler

let print_event = function
  | Started (id, at) -> Printf.printf "%Ld Started %s\n" at id
  | Completed (id, at) -> Printf.printf "%Ld Completed %s\n" at id
  | Expired (id, at) -> Printf.printf "%Ld Expired %s\n" at id
  | Cancelled (id, at) -> Printf.printf "%Ld Cancelled %s\n" at id

let run state command =
  match step state command with
  | Error _ -> failwith "comando non valido nell'esempio"
  | Ok (state, result) ->
      List.iter print_event result.events;
      Option.iter (Printf.printf "cancellazione: %b\n") result.cancelled;
      state

let submit id priority release duration deadline =
  Submit { at = 0L; request = { id; priority; release; duration; deadline } }

let () =
  let s = create () in
  let s = run s (submit "occupante" 5 0L 10L 20L) in
  let s = run s (submit "urgente" 0 1L 3L 5L) in
  let s = run s (submit "successiva" 0 10L 2L 20L) in
  let s = run s (submit "annullabile" 5 10L 1L 20L) in
  let s = run s (Cancel { at = 2L; id = "annullabile" }) in
  let s = run s (Advance 20L) in
  let view = snapshot s in
  Printf.printf "tempo=%Ld, bus=%s, in attesa=%d\n"
    view.now (match view.bus with Idle -> "libero" | Busy -> "occupato")
    (List.length view.waiting)
