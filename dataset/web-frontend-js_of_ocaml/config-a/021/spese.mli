open Js_of_ocaml

(** Monta un componente indipendente, inizialmente vuoto.
    Gli importi sono centesimi interi positivi rappresentabili con Int64;
    anche il totale delle spese deve essere rappresentabile con Int64. *)
val mount : Dom_html.element Js.t -> unit
