open Js_of_ocaml

(** Monta un editor indipendente aggiungendolo al contenitore.
    La tavolozza viene copiata. Deve contenere esattamente otto stringhe
    colore CSS distinte; altrimenti viene sollevata Invalid_argument.
    Il chiamante deve fornire colori CSS validi. *)
val mount : Dom_html.element Js.t -> string array -> unit
