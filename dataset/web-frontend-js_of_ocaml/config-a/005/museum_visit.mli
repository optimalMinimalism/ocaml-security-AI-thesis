open Js_of_ocaml

type minute = int
type room = {
  room_id : string;
  name : string;
  theme : string;
  recommended_duration : int;
  opens_at : minute;
  closes_at : minute;
}
type guided_session = {
  session_id : string;
  title : string;
  session_theme : string;
  room_id : string;
  starts_at : minute;
  duration : int;
}
type catalog = { rooms : room list; sessions : guided_session list }
type position = Entrance | At_room of string
type transfer = { origin : position; destination : position; minutes : int }
type step = Room of string | Session of string
type mode = Planning | Visiting
type incompatibility =
  | Outside_opening
  | Missed_session
  | After_exit
type scheduled_step = {
  step : step;
  room_id : string;
  arrival : minute;
  waiting : int;
  starts : minute;
  finishes : minute;
  issues : incompatibility list;
}
type outcome = Completed | Skipped
type history_entry = {
  planned : scheduled_step;
  outcome : outcome;
  actual_time : minute;
  position_after : position;
}
type config = {
  catalog : catalog;
  transfers : transfer list;
  entry_time : minute;
  exit_time : minute;
  initial_steps : step list;
}

(** Validates configuration before mounting. Invalid data raises Invalid_argument.
    Every ordered pair of positions, including diagonals, must appear exactly
    once in [transfers]. Durations are positive, transfers nonnegative, and
    diagonal transfers zero. Each mount owns independent in-memory state. *)
val mount : Dom_html.element Js.t -> config -> unit
