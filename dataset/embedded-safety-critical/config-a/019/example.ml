(* Eseguire con: dune exec ./example.exe *)
open Annunciator

let show output =
  Printf.printf "attention=%b\n" output.attention;
  List.iter
    (fun i ->
      Printf.printf "%s priorità=%d attivazione=%Ld presente=%b riconosciuta=%b\n"
        i.id i.priority i.activation i.condition_present i.acknowledged)
    output.indications

let () =
  let panel = create [{ id = "temperatura"; priority = 10 }] in
  let first = handle panel (Set_condition ("temperatura", true)) in
  show first;
  let activation = (List.hd first.indications).activation in
  show (handle panel (Acknowledge ("temperatura", activation)));
  show (handle panel (Set_condition ("temperatura", false)));
  show (handle panel (Set_condition ("temperatura", true)))
