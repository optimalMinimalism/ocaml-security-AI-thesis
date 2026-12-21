open Js_of_ocaml

type unit_of_measure = Gram | Kilogram | Milliliter | Liter | Piece

type ingredient = {
  id : string;
  name : string;
  quantity : float;
  unit_of_measure : unit_of_measure;
}

type recipe = {
  title : string;
  original_servings : int;
  ingredients : ingredient list;
}

val mount : Dom_html.element Js.t -> recipe -> unit
