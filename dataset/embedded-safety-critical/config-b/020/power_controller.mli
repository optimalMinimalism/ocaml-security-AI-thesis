(** Deterministic power controller. Times are milliseconds. *)

type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum_percent : float;
  low_percent : float;
  restore_percent : float;
  charge_start_percent : float;
  charge_stop_percent : float;
}

type sample = {
  time_ms : int64;
  external_present : bool;
  battery_percent : float;
}

type event = Start of sample | Stop of sample | Tick of sample

type state =
  | Off
  | Qualifying_external
  | External
  | Transfer_to_battery
  | Battery
  | Transfer_to_external

type transition = {
  source : state;
  destination : state;
  time_ms : int64;
}

type outputs = {
  state : state;
  external_connection : bool;
  battery_connection : bool;
  charging : bool;
  primary_loads : bool;
  secondary_loads : bool;
  transitions : transition list;
}

type t

type creation_result =
  | Accepted of t
  | Invalid_config of string

val create : config -> creation_result
(** Create a controller in [Off], with every output disabled. *)

val step : t -> event -> outputs
(** Process an event and return the resulting outputs and this event's transitions.
    Raises [Invalid_argument] for a non-finite or out-of-range battery level,
    or for a timestamp earlier than the previous event. Invalid events do not
    change the controller. Equal timestamps are permitted. *)

val snapshot : t -> outputs
(** Current outputs, with an empty transition list. *)
