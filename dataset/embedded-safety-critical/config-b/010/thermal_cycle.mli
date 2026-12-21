(** Deterministic thermal cycle controller. Times are integer logical ticks. *)

type phase = {
  name : string;
  target : float;
  rate : float;
  tolerance : float;
  stabilization_ticks : int;
  holding_ticks : int;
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

type substate = Ramp | Stabilization | Holding

type status = Idle | Active | Completed

type suspension_reason = Operator | Probes_unavailable

type snapshot = {
  tick : int;
  status : status;
  phase_index : int option;
  phase : phase option;
  substate : substate option;
  suspension_reasons : suspension_reason list;
  process_temperature : float option;
  reference : float option;
  stabilization_count : int;
  holding_count : int;
  heater : bool;
  fan : bool;
}

type event =
  | Cycle_started
  | Substate_changed of substate
  | Suspended
  | Resumed
  | Phase_completed of int * string
  | Cycle_completed

type t

(** Validates configuration and recipe. *)
val create : config -> recipe -> (t, string) result

(** Returns the new state, its snapshot and events in transition order.
    An error leaves the input state unchanged. *)
val step : t -> command -> (t * snapshot * event list, string) result

val snapshot : t -> snapshot
