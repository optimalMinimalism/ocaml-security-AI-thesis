type photo = {
  id : int;
  title : string;
  album : string;
  thumbnail_url : string;
  full_url : string;
}

val mount : Js_of_ocaml.Dom_html.element Js_of_ocaml.Js.t -> photo list -> unit
