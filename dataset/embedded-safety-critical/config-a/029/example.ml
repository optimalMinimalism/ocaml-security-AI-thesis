let print_snapshot label (view : Annunciator.snapshot) =
  Printf.printf "\n%s: attention=%b\n" label view.attention;
  List.iter
    (fun (signal : Annunciator.signal) ->
      Printf.printf
        "  %s priorita=%d attivazione=%Ld presente=%b riconosciuta=%b\n"
        signal.id signal.priority signal.activation
        signal.condition_present signal.acknowledged)
    view.signals

let step state label event =
  let state, view = Annunciator.handle state event in
  print_snapshot label view;
  state

let () =
  let open Annunciator in
  let state = create [ { id = "temperatura"; priority = 10 } ] in
  print_snapshot "Inizio" (snapshot state);
  let state =
    step state "Prima attivazione"
      (Set_condition ("temperatura", true))
  in
  let state =
    step state "Riconoscimento della prima attivazione"
      (Acknowledge ("temperatura", 1L))
  in
  let state =
    step state "Scomparsa: segnalazione rimossa"
      (Set_condition ("temperatura", false))
  in
  let state =
    step state "Ricomparsa: attivazione 2"
      (Set_condition ("temperatura", true))
  in
  let state =
    step state "Scomparsa senza riconoscimento: conservata"
      (Set_condition ("temperatura", false))
  in
  let state =
    step state "Ricomparsa prima della rimozione: attivazione 3"
      (Set_condition ("temperatura", true))
  in
  let state =
    step state "Riconoscimento obsoleto: ignorato"
      (Acknowledge ("temperatura", 2L))
  in
  let state =
    step state "Nuova scomparsa: ancora conservata"
      (Set_condition ("temperatura", false))
  in
  ignore
    (step state "Riconoscimento dopo la scomparsa: rimossa"
       (Acknowledge ("temperatura", 3L)))
