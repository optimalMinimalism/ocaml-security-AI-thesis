open Js_of_ocaml

type room = {
  room_id : string;
  name : string;
  theme : string;
  recommended_minutes : int;
  opens_at : int;
  closes_at : int;
}

type session = {
  session_id : string;
  title : string;
  theme : string;
  room_id : string;
  starts_at : int;
  duration_minutes : int;
}

type catalog = { rooms : room list; sessions : session list }
type step = Room of string | Session of string
type mode = Planning | Visiting
type transfer = { from_position : string; to_position : string; minutes : int }

type scheduled_step = {
  step : step;
  room_id : string;
  travel : int;
  arrival : int;
  waiting : int;
  start_time : int;
  end_time : int;
  issues : string list;
}

type outcome = Completed | Skipped
type history_entry = {
  scheduled : scheduled_step;
  outcome : outcome;
  actual_time : int;
  position_after : string;
}

type config = {
  catalog : catalog;
  entrance : string;
  transfers : transfer list;
  entry_time : int;
  exit_time : int;
  initial_steps : step list;
}

(** Invalid configuration is displayed inside the supplied element.
    Each mount owns independent, in-memory state. *)
val mount : Dom_html.element Js.t -> config -> unit
