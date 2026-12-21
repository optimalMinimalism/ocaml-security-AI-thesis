open Js_of_ocaml
open Departure_board

let departures = [
  { id = "A1"; line = "10"; destination = "Centro"; platform = "1"; scheduled = 600; delay = 0 };
  { id = "A2"; line = "10"; destination = "Centro"; platform = "1"; scheduled = 620; delay = 5 };
  { id = "A3"; line = "10"; destination = "Centro"; platform = "2"; scheduled = 660; delay = 0 };
  { id = "B1"; line = "20"; destination = "Stazione"; platform = "3"; scheduled = 610; delay = 0 };
  { id = "B2"; line = "20"; destination = "Stazione"; platform = "3"; scheduled = 630; delay = 0 };
]

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some root -> mount root ~now:600 departures
  | None -> failwith "Elemento #app non trovato"
