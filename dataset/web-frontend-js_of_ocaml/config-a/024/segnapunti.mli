open Js_of_ocaml

(** Monta un segnapunti indipendente nel contenitore, sostituendone il contenuto.
    Stato e cronologia restano in memoria fino al ricaricamento della pagina. *)
val mount : Dom_html.element Js.t -> unit
