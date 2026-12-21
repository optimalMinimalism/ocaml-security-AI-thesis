open Js_of_ocaml
open Watering_board

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
      let root =
        Js.Opt.get (Dom_html.document##getElementById (Js.string "watering-board"))
          (fun () -> failwith "Contenitore watering-board assente")
      in
      let plants = [
        { id = 1; name = "Monstera"; room = "Salotto";
          watering_interval_days = 7;
          last_watered = date_of_string "2026-12-10" };
        { id = 2; name = "Pothos"; room = "Cucina";
          watering_interval_days = 7;
          last_watered = date_of_string "2026-12-14" };
        { id = 3; name = "Sansevieria"; room = "Camera";
          watering_interval_days = 14;
          last_watered = date_of_string "2026-12-15" };
      ] in
      mount root ~today:(date_of_string "2026-12-21") plants;
      Js._false)
