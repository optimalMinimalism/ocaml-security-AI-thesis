open Contact_panel

let unwrap = function
  | Ok value -> value
  | Error message -> failwith message

let apply state command =
  let state, events = unwrap (step state command) in
  List.iter
    (fun (event : event) ->
      Printf.printf "Evento: %s = %b a %Ld ms\n"
        event.id event.level event.confirmed_at_ms)
    events;
  state

let () =
  let state = unwrap (create [
    { id = "start"; initial_level = false; debounce_ms = 20L };
    { id = "stop"; initial_level = true; debounce_ms = 10L };
  ]) in
  (* Rimbalzo annullato: true dura solo 7 ms. *)
  let state = apply state
      (Sample { at_ms = 5L; id = "start"; level = true }) in
  let state = apply state
      (Sample { at_ms = 12L; id = "start"; level = false }) in
  (* Nuovo cambiamento: il campione ripetuto conserva la scadenza a 50 ms. *)
  let state = apply state
      (Sample { at_ms = 30L; id = "start"; level = true }) in
  let state = apply state
      (Sample { at_ms = 40L; id = "start"; level = true }) in
  let state = apply state (Advance { at_ms = 55L }) in
  let photo = snapshot state in
  Printf.printf "Fotografia a %Ld ms:\n" photo.at_ms;
  List.iter
    (fun (contact : contact_snapshot) ->
      Printf.printf "  %s: confermato=%b osservato=%b pendente=%b\n"
        contact.id contact.confirmed_level contact.observed_level
        (Option.is_some contact.pending))
    photo.contacts
