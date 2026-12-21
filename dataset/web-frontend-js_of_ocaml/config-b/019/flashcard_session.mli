open Js_of_ocaml

type card = {
  id : string;
  category : string;
  question : string;
  answer : string;
}

val mount : Dom_html.element Js.t -> card list -> unit
