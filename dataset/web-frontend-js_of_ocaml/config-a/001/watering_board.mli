open Js_of_ocaml

type date = { year : int; month : int; day : int }

type plant = {
  id : int;
  name : string;
  room : string;
  watering_interval_days : int;
  last_watered : date;
}

(** Interpreta una data YYYY-MM-DD. Solleva Invalid_argument per date
    non valide. Sono supportati gli anni da 0001 a 9999. *)
val date_of_string : string -> date

(** Monta il componente sostituendo il contenuto del contenitore.
    Gli identificativi devono essere unici e gli intervalli positivi.
    Anche date e intervalli non validi causano Invalid_argument.
    Ogni montaggio mantiene uno stato indipendente in memoria. *)
val mount : Dom_html.element Js.t -> today:date -> plant list -> unit
