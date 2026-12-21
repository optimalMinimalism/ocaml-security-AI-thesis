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
  servings : int;
  ingredients : ingredient list;
}

(** Sostituisce il contenuto del contenitore con un componente indipendente.
    Solleva Invalid_argument per porzioni originali non positive, quantità
    non positive o non finite, oppure identificativi duplicati. *)
val mount : Dom_html.element Js.t -> recipe -> unit
