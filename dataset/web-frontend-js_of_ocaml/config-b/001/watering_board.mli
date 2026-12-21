open Js_of_ocaml

(** Data gregoriana, senza orario o fuso orario. *)
type date

(** Accetta esattamente YYYY-MM-DD, con anno da 0001 a 9999.
    Solleva Invalid_argument per date non valide. *)
val date_of_string : string -> date
val string_of_date : date -> string

type plant = {
  id : int;
  name : string;
  room : string;
  interval_days : int;
  last_watered : date;
}

(** Sostituisce il contenuto del contenitore. Gli identificativi devono
    essere univoci e gli intervalli strettamente positivi.
    Ogni montaggio mantiene uno stato indipendente in memoria. *)
val mount : Dom_html.element Js.t -> today:date -> plant list -> unit
