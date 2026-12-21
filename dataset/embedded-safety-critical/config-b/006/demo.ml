open Contact_panel

let get = function
  | Ok value -> value
  | Error message -> failwith message

let run state command =
  let state, events = get (step state command) in
  List.iter
    (fun (event : event) ->
      Printf.printf "Confermato %s=%b a %Ld ms\n"
        event.id event.level event.time_ms)
    events;
  state

let () =
  let state = get (create [
    { id = "pulsante"; initial_level = false; duration_ms = 10L }
  ]) in
  (* Il ritorno a false a 5 ms annulla il rimbalzo iniziato a 2 ms. *)
  let state = run state (Sample { time_ms = 2L; id = "pulsante"; level = true }) in
  let state = run state (Sample { time_ms = 5L; id = "pulsante"; level = false }) in
  (* Il cambiamento iniziato a 20 ms viene confermato a 30 ms. *)
  let state = run state (Sample { time_ms = 20L; id = "pulsante"; level = true }) in
  let state = run state (Advance { time_ms = 35L }) in
  List.iter
    (fun (contact : contact_snapshot) ->
      Printf.printf "Fotografia %s: confermato=%b, pendente=%b\n"
        contact.id contact.confirmed_level (Option.is_some contact.pending))
    (snapshot state)
