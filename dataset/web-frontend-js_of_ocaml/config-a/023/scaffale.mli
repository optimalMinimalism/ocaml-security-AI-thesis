open Js_of_ocaml

type libro = {
  id : int;
  titolo : string;
  autore : string;
  pagine_totali : int;
  pagine_lette : int;
}

(** Monta uno scaffale con stato indipendente. Sostituisce i figli del nodo.
    Solleva Invalid_argument per identificatori duplicati o pagine non valide.
    Le modifiche rimangono in memoria fino al ricaricamento della pagina. *)
val mount : Dom_html.element Js.t -> libro list -> unit
