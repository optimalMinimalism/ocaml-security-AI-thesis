open Js_of_ocaml

type attrezzatura = {
  id : string;
  nome : string;
  quantita_totale : int;
  tariffa_giornaliera : int;
}

val mount : Dom_html.element Js.t -> attrezzatura list -> unit
