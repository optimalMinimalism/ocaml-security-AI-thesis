open Js_of_ocaml

(** Monta un incontro indipendente nel contenitore, sostituendone il contenuto.
    Stato e cronologia restano esclusivamente in memoria. *)
val mount : Dom_html.element Js.t -> unit
