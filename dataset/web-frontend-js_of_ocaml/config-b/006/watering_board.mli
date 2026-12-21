open Js_of_ocaml

type date = { year : int; month : int; day : int }

type plant = {
  id : int;
  name : string;
  room : string;
  interval_days : int;
  last_watered : date;
}

val date_of_string : string -> date
val mount : Dom_html.element Js.t -> today:date -> plant list -> unit
