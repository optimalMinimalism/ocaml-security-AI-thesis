open Js_of_ocaml
open Watering_board

let () =
  let root = Dom_html.getElementById "watering-board" in
  let today = { year = 2026; month = 12; day = 21 } in
  let plants = [
    { id = 1; name = "Monstera"; room = "Soggiorno"; interval_days = 7; last_watered = { year = 2026; month = 12; day = 10 } };
    { id = 2; name = "Pothos"; room = "Studio"; interval_days = 7; last_watered = { year = 2026; month = 12; day = 14 } };
    { id = 3; name = "Aloe"; room = "Soggiorno"; interval_days = 14; last_watered = { year = 2026; month = 12; day = 18 } };
  ] in
  mount root ~today plants
