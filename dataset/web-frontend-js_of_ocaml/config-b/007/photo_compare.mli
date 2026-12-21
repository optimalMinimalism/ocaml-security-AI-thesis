open Js_of_ocaml

type photo = {
  id : int;
  title : string;
  album : string;
  thumbnail_url : string;
  image_url : string;
}

val mount : Dom_html.element Js.t -> photo list -> unit
