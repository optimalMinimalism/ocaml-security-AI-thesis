open Js_of_ocaml

type libro = {
  id : int;
  titolo : string;
  autore : string;
  pagine_totali : int;
  pagine_lette : int;
}

(** Monta uno scaffale con stato locale in memoria.
    Solleva [Invalid_argument] per identificatori duplicati o pagine non valide.
    I dati iniziali vengono copiati; ogni montaggio ha uno stato indipendente. *)
val mount : Dom_html.element Js.t -> libro list -> unit
