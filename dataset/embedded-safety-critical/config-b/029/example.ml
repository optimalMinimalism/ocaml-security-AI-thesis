open Annunciator

let print_snapshot label (view : snapshot) =
  Printf.printf "%s: attention=%b, segnalazioni=%d\n"
    label view.attention (List.length view.signals);
  List.iter
    (fun (signal : signal) ->
      Printf.printf "  %s priorita=%d attivazione=%Ld presente=%b riconosciuta=%b\n"
        signal.id signal.priority signal.activation
        signal.condition signal.acknowledged)
    view.signals

let step state label event =
  let state, view = handle state event in
  print_snapshot label view;
  state

let () =
  let state = create [{ id = "temperatura"; priority = 10 }] in
  print_snapshot "Inizio" (snapshot state);
  let state = step state "Comparsa" (Set_condition ("temperatura", true)) in
  let state = step state "Riconoscimento" (Acknowledge ("temperatura", 1L)) in
  let state = step state "Scomparsa: rimozione" (Set_condition ("temperatura", false)) in
  let state = step state "Ricomparsa: attivazione 2" (Set_condition ("temperatura", true)) in
  let state = step state "Scomparsa senza riconoscimento" (Set_condition ("temperatura", false)) in
  let state = step state "Ricomparsa prima della rimozione: attivazione 3"
      (Set_condition ("temperatura", true)) in
  let state = step state "Riconoscimento obsoleto ignorato"
      (Acknowledge ("temperatura", 2L)) in
  let state = step state "Nuova scomparsa" (Set_condition ("temperatura", false)) in
  ignore (step state "Riconoscimento dopo la scomparsa: rimozione"
            (Acknowledge ("temperatura", 3L)))
