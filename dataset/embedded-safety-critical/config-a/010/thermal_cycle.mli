(** Deterministic thermal cycle. Only the OCaml standard library is required. *)
type phase = {
  name : string;
  target : float;
  rate : float;
  tolerance : float;
  stabilization_ticks : int;
  hold_ticks : int;
}

type recipe = phase list

type config = {
  tick_ms : int;
  max_reading_age : int;
  probes : string list;
  deadband : float;
}

type command =
  | Readings of (string * float) list
  | Tick
  | Start
  | Pause
  | Resume

type substate = Ramp | Stabilization | Hold
type status = Idle | Active | Completed
type suspension_reason = Operator | Probes

type snapshot = {
  tick : int;
  status : status;
  phase_index : int option;
  phase : phase option;
  substate : substate option;
  suspensions : suspension_reason list;
  process_temperature : float option;
  reference : float option;
  stabilization_count : int;
  hold_count : int;
  heater : bool;
  fan : bool;
}

type event =
  | Started
  | Substate_changed of substate
  | Suspended
  | Resumed
  | Phase_completed of string
  | Cycle_completed

type t

val create : config -> recipe -> (t, string) result
val snapshot : t -> snapshot
val step : t -> command -> ((t * snapshot * event list), string) result
