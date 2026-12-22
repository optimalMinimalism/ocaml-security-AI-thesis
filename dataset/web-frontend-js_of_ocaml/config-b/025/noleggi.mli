open Js_of_ocaml

type attrezzatura = {
  id : string;
  nome : string;
  quantita_totale : int;
  tariffa_giornaliera_centesimi : int;
}

(** Crea un componente indipendente, sostituendo il contenuto del nodo.
    Gli identificatori del catalogo devono essere non vuoti e univoci;
    le quantità positive e le tariffe non negative.
    Un catalogo non valido causa Invalid_argument prima di modificare il DOM.
    I dati rimangono esclusivamente nella memoria del componente. *)
val mount : Dom_html.element Js.t -> attrezzatura list -> unit
