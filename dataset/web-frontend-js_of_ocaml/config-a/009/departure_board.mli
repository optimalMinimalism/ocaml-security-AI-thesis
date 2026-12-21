open Js_of_ocaml

type departure = {
  id : string;
  line : string;
  destination : string;
  platform : string;
  scheduled : int;
  delay : int;
}

val mount : Dom_html.element Js.t -> now:int -> departure list -> unit
