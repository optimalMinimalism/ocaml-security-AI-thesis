type card = {
  id : string;
  category : string;
  question : string;
  answer : string;
}

val mount : Dom_html.element Js_of_ocaml.Js.t -> card list -> unit
