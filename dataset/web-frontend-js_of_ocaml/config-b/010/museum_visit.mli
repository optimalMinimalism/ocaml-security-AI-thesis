type room = {
  id : string;
  name : string;
  theme : string;
  duration : int;
  opens : int;
  closes : int;
}

type session = {
  id : string;
  title : string;
  theme : string;
  room_id : string;
  starts : int;
  duration : int;
}

type stop = Room of string | Session of string
type mode = Planning | Visiting
type outcome = Completed | Skipped

type history_entry = {
  stop : stop;
  outcome : outcome;
  actual_time : int;
}

type scheduled_stop = {
  stop : stop;
  arrival : int;
  waiting : int;
  start_time : int;
  end_time : int;
  problems : string list;
}

type config = {
  rooms : room list;
  sessions : session list;
  entry_position : string;
  transfers : (string * string * int) list;
  entry_time : int;
  exit_time : int;
}

val mount : Dom_html.element Js_of_ocaml.Js.t -> config -> unit
