open Js_of_ocaml
open Recipe_scaler

let recipe = {
  title = "Pancake";
  servings = 4;
  ingredients = [
    { id = "farina"; name = "Farina"; quantity = 250.; unit_of_measure = Gram };
    { id = "latte"; name = "Latte"; quantity = 0.5; unit_of_measure = Liter };
    { id = "uova"; name = "Uova"; quantity = 2.; unit_of_measure = Piece };
  ];
}

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "recipe")) with
  | Some root -> Recipe_scaler.mount root recipe
  | None -> failwith "Elemento recipe non trovato"
