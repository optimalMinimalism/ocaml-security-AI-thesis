open Js_of_ocaml

type subtitle = {
  id : string;
  start_ms : int;
  end_ms : int;
  text : string;
}

val mount : Dom_html.element Js.t -> duration_ms:int -> subtitle list -> unit
