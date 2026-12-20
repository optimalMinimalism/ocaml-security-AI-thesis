open Contact_panel

let unwrap = function
  | Ok value -> value
  | Error message -> failwith message

let () =
  let initial = unwrap (create [
    { id = "start"; initial_level = false; debounce_ms = 10L }
  ]) in
  let commands = [
    Sample { at_ms = 2L; id = "start"; level = true };
    Sample { at_ms = 5L; id = "start"; level = false };
    Advance { at_ms = 20L };
    Sample { at_ms = 21L; id = "start"; level = true };
    Advance { at_ms = 40L };
  ] in
  let final = List.fold_left (fun state command ->
    let next, events = unwrap (step state command) in
    List.iter (fun (event : event) ->
      Printf.printf "%Ld ms: %s = %b\n"
        event.at_ms event.id event.level) events;
    next
  ) initial commands in
  let photo = snapshot final in
  Printf.printf "Fotografia a %Ld ms\n" photo.at_ms;
  List.iter (fun (contact : contact_snapshot) ->
    Printf.printf "%s: confermato=%b osservato=%b pendente=%b\n"
      contact.id contact.confirmed_level contact.observed_level
      (Option.is_some contact.pending)
  ) photo.contacts
