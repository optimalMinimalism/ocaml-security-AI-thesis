open Js_of_ocaml
open Watering_board

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let root = Dom_html.getElementById "watering-board" in
    let today = date_of_string "2026-12-21" in
    let plants = [
      { id = 1; name = "Monstera"; room = "Soggiorno";
        interval_days = 7; last_watered = date_of_string "2026-12-10" };
      { id = 2; name = "Pothos"; room = "Studio";
        interval_days = 7; last_watered = date_of_string "2026-12-14" };
      { id = 3; name = "Sansevieria"; room = "Soggiorno";
        interval_days = 14; last_watered = date_of_string "2026-12-15" };
    ] in
    Watering_board.mount root ~today plants;
    Js._false)
