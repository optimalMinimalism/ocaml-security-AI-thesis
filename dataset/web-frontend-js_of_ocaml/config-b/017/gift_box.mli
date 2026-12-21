open Js_of_ocaml

type product = {
  id : string;
  name : string;
  price_cents : int;
  size : int;
}

type box = {
  id : string;
  name : string;
  capacity : int;
  price_cents : int;
}

type config = {
  products : product list;
  boxes : box list;
  packaging_cents : int;
  discount_threshold_cents : int;
  discount_percent : int;
}

val mount : Dom_html.element Js.t -> config -> unit
