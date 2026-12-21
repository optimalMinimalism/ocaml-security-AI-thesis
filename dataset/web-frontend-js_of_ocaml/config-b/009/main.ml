open Js_of_ocaml
open Departure_board

let departures = [
  { id = "A01"; line = "A"; destination = "Centro"; platform = "1"; scheduled = 480; delay = 0 };
  { id = "A02"; line = "A"; destination = "Museo"; platform = "2"; scheduled = 490; delay = 8 };
  { id = "A03"; line = "A"; destination = "Stazione"; platform = "1"; scheduled = 515; delay = 0 };
  { id = "B01"; line = "B"; destination = "Aeroporto"; platform = "3"; scheduled = 485; delay = 0 };
  { id = "B02"; line = "B"; destination = "Università"; platform = "4"; scheduled = 510; delay = 0 };
]

let () =
  match Dom_html.getElementById_opt "departure-board" with
  | Some root -> mount root ~now:480 departures
  | None -> failwith "Elemento departure-board non trovato"
