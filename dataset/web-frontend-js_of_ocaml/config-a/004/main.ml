open Js_of_ocaml
open Departure_board

let departures = [
  { id = "A01"; line = "10"; destination = "Centro"; platform = "1";
    scheduled_minute = 480; initial_delay = 0 };
  { id = "A02"; line = "20"; destination = "Aeroporto"; platform = "2";
    scheduled_minute = 485; initial_delay = 10 };
  { id = "A03"; line = "10"; destination = "Università"; platform = "1";
    scheduled_minute = 495; initial_delay = 0 };
  { id = "A04"; line = "20"; destination = "Aeroporto"; platform = "3";
    scheduled_minute = 510; initial_delay = 0 };
  { id = "A05"; line = "10"; destination = "Centro"; platform = "1";
    scheduled_minute = 525; initial_delay = 5 };
]

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let root = Dom_html.getElementById "app" in
    Departure_board.mount root ~now:480 departures;
    Js._false)
