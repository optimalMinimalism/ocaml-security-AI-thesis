type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum : float;
  low : float;
  restore : float;
  charge_start : float;
  charge_end : float;
}

type sample = {
  at_ms : int64;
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

type transition = { source : state; destination : state; at_ms : int64 }

type output = {
  state : state;
  external_connected : bool;
  battery_connected : bool;
  charging : bool;
  primary_loads : bool;
  secondary_loads : bool;
  transitions : transition list;
}

type t

type creation_result = Accepted of t | Invalid_config of string

val create : config -> creation_result
(** [step] raises [Invalid_argument] for a non-finite or out-of-range battery
    sample, or for an event earlier than the previous event. The controller is
    unchanged when validation fails. *)
val step : t -> event -> output
(** [snapshot] reports the current commands without event transitions. *)
val snapshot : t -> output
