open Annunciator

let print_output label output =
  Printf.printf "%s: attention=%b\n" label output.attention;
  List.iter
    (fun (a : annunciation) ->
      Printf.printf "  %s priorità=%d attivazione=%Ld presente=%b riconosciuta=%b\n"
        a.id a.priority a.activation a.condition_present a.acknowledged)
    output.annunciations

let () =
  let panel = create [ { id = "temperatura"; priority = 10 } ] in
  let show label event =
    let output = handle panel event in
    print_output label output;
    output
  in
  let first = show "Attivazione" (Set_condition ("temperatura", true)) in
  let activation = (List.hd first.annunciations).activation in
  ignore (show "Riconoscimento" (Acknowledge ("temperatura", activation)));
  ignore (show "Scomparsa" (Set_condition ("temperatura", false)));
  ignore (show "Ricomparsa" (Set_condition ("temperatura", true)))
