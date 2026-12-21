open Contact_panel

let unwrap = function Ok value -> value | Error message -> failwith message

let run state command =
  let state, events = unwrap (step state command) in
  List.iter (fun (event : event) ->
    Printf.printf "%Ld ms: %s = %b\n" event.time event.id event.level
  ) events;
  state

let () =
  let state = unwrap (create [
    { id = "start"; initial_level = false; debounce_ms = 10L }
  ]) in
  let state = run state (Sample { time = 1L; id = "start"; level = true }) in
  let state = run state (Sample { time = 5L; id = "start"; level = false }) in
  let state = run state (Sample { time = 20L; id = "start"; level = true }) in
  let state = run state (Advance { time = 35L }) in
  List.iter (fun (contact : contact_snapshot) ->
    Printf.printf "%s confirmed: %b\n" contact.id contact.confirmed_level
  ) (snapshot state)
