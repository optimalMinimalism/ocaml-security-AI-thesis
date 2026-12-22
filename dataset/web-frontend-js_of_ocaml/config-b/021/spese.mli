open Js_of_ocaml

(** Monta un componente con stato iniziale vuoto, indipendente dagli altri mount.
    I partecipanti ricevono i centesimi residui nell'ordine di inserimento
    dei coinquilini. Lo stato rimane soltanto in memoria. *)
val mount : Dom_html.element Js.t -> unit
