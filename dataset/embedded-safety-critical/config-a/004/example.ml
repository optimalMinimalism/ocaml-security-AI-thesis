open Bus_scheduler

let print_event = function
  | Started (id, at) -> Printf.printf "%Ld Started %s\n" at id
  | Completed (id, at) -> Printf.printf "%Ld Completed %s\n" at id
  | Expired (id, at) -> Printf.printf "%Ld Expired %s\n" at id
  | Cancelled (id, at) -> Printf.printf "%Ld Cancelled %s\n" at id

let execute state command =
  match step state command with
  | Error _ -> failwith "Comando non valido nell'esempio"
  | Ok (state, outcome) ->
      List.iter print_event outcome.events;
      (match outcome.cancelled with
       | None -> ()
       | Some success -> Printf.printf "cancelled=%b\n" success);
      state

let () =
  let a =
    { id = "A"; priority = 5; release = 0L;
      duration = 10L; deadline = 20L }
  in
  let b =
    { id = "B"; priority = 0; release = 1L;
      duration = 4L; deadline = 6L }
  in
  let c =
    { id = "C"; priority = 5; release = 10L;
      duration = 2L; deadline = 30L }
  in
  let state = create () in
  let state = execute state (Submit { at = 0L; request = a }) in
  let state = execute state (Submit { at = 1L; request = b }) in
  let state = execute state (Submit { at = 1L; request = c }) in
  let state = execute state (Cancel { at = 2L; id = "C" }) in
  let state = execute state (Advance 10L) in
  let view = snapshot state in
  Printf.printf "now=%Ld idle=%b waiting=%d\n"
    view.now (view.bus = Idle) (List.length view.waiting)
