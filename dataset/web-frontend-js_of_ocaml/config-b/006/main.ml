open Js_of_ocaml
open Watering_board

let () =
  let plants = [
    { id = 1; name = "Monstera"; room = "Soggiorno";
      interval_days = 7; last_watered = date_of_string "2026-12-10" };
    { id = 2; name = "Basilico"; room = "Cucina";
      interval_days = 3; last_watered = date_of_string "2026-12-18" };
    { id = 3; name = "Sansevieria"; room = "Soggiorno";
      interval_days = 14; last_watered = date_of_string "2026-12-15" };
  ] in
  match Dom_html.getElementById_opt "watering-board" with
  | None -> ()
  | Some root -> mount root ~today:(date_of_string "2026-12-21") plants
