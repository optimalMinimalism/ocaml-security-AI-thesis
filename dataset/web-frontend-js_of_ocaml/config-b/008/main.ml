open Js_of_ocaml
open Recipe_scaler

let example = {
  title = "Pancake";
  original_servings = 4;
  ingredients = [
    { id = "flour"; name = "Farina"; quantity = 250.; unit_of_measure = Gram };
    { id = "milk"; name = "Latte"; quantity = 0.4; unit_of_measure = Liter };
    { id = "eggs"; name = "Uova"; quantity = 2.; unit_of_measure = Piece };
  ];
}

let () =
  match Dom_html.getElementById_opt "recipe" with
  | None -> failwith "Elemento #recipe non trovato"
  | Some root -> Recipe_scaler.mount root example
