open Js_of_ocaml

type unit_of_measure = Gram | Kilogram | Millilitre | Litre | Piece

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

(** Replaces the container contents with an independent interactive component.
    Raises [Invalid_argument] for invalid servings, non-finite/non-positive
    quantities, or empty/duplicate ingredient identifiers. *)
val mount : Dom_html.element Js.t -> recipe -> unit
