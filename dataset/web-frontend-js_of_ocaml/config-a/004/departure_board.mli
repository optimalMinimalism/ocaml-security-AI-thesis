open Js_of_ocaml

type departure = {
  id : string;
  line : string;
  destination : string;
  platform : string;
  scheduled_minute : int;
  initial_delay : int;
}

(** Monta un tabellone indipendente, sostituendo il contenuto del contenitore.
    I ritardi iniziali devono essere non negativi; altrimenti solleva
    [Invalid_argument]. Gli identificativi dovrebbero essere univoci.
    Gli orari sono minuti assoluti: non vengono ridotti modulo un giorno. *)
val mount : Dom_html.element Js.t -> now:int -> departure list -> unit
