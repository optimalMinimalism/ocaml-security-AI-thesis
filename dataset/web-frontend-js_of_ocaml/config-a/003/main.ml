open Js_of_ocaml
open Recipe_scaler

let example = {
  title = "Pancake per quattro";
  servings = 4;
  ingredients = [
    { id = "farina"; name = "Farina"; quantity = 250.;
      unit_of_measure = Gram };
    { id = "zucchero"; name = "Zucchero"; quantity = 0.05;
      unit_of_measure = Kilogram };
    { id = "latte"; name = "Latte"; quantity = 300.;
      unit_of_measure = Millilitre };
    { id = "acqua"; name = "Acqua"; quantity = 0.1;
      unit_of_measure = Litre };
    { id = "uova"; name = "Uova"; quantity = 2.;
      unit_of_measure = Piece };
  ];
}

let () =
  Dom_html.window##.onload := Dom_html.handler (fun _ ->
    Recipe_scaler.mount (Dom_html.getElementById "app") example;
    Js._false)
