open Js_of_ocaml

type photo = {
  id : int;
  title : string;
  album : string;
  thumbnail_url : string;
  full_url : string;
}

(** Monta un componente indipendente, sostituendo il contenuto del contenitore.
    Gli identificativi devono essere univoci; altrimenti solleva Invalid_argument
    prima di modificare il DOM. *)
val mount : Dom_html.element Js.t -> photo list -> unit
