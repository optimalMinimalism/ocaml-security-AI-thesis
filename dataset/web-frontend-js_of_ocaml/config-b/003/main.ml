open Js_of_ocaml
open Recipe_scaler

let example = {
  title = "Pancake per quattro";
  original_servings = 4;
  ingredients = [
    { id = "flour"; name = "Farina"; quantity = 250.; unit_of_measure = Gram };
    { id = "sugar"; name = "Zucchero"; quantity = 0.04; unit_of_measure = Kilogram };
    { id = "milk"; name = "Latte"; quantity = 0.3; unit_of_measure = Litre };
    { id = "oil"; name = "Olio"; quantity = 20.; unit_of_measure = Millilitre };
    { id = "eggs"; name = "Uova"; quantity = 2.; unit_of_measure = Piece };
  ];
}

let () =
  match Js.Opt.to_option (Dom_html.document##getElementById (Js.string "app")) with
  | Some container -> Recipe_scaler.mount container example
  | None -> failwith "Contenitore #app non trovato"
