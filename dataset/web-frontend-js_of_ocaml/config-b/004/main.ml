open Js_of_ocaml
open Departure_board

let departures = [
  { id = "A01"; line = "10"; destination = "Centro";
    platform = "1"; scheduled_minute = 1430; initial_delay = 0 };
  { id = "A02"; line = "20"; destination = "Aeroporto";
    platform = "2"; scheduled_minute = 1428; initial_delay = 8 };
  { id = "A03"; line = "10"; destination = "Centro";
    platform = "1"; scheduled_minute = 1440; initial_delay = 0 };
  { id = "A04"; line = "20"; destination = "Aeroporto";
    platform = "3"; scheduled_minute = 1460; initial_delay = 0 };
  { id = "A05"; line = "10"; destination = "Centro";
    platform = "1"; scheduled_minute = 1475; initial_delay = 0 };
]

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    let root = Dom_html.getElementById "departure-board" in
    Departure_board.mount root ~now:1430 departures;
    Js._false)
