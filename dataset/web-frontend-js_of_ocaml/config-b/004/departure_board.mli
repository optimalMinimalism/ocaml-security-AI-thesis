open Js_of_ocaml

type departure = {
  id : string;
  line : string;
  destination : string;
  platform : string;
  scheduled_minute : int;
  initial_delay : int;
}

(** Monta un componente indipendente, sostituendo il contenuto del contenitore.
    Gli identificativi devono essere univoci; tutti i minuti devono essere
    non negativi e gli orari effettivi rappresentabili come [int].
    Solleva [Invalid_argument] per dati iniziali non validi. *)
val mount : Dom_html.element Js.t -> now:int -> departure list -> unit
