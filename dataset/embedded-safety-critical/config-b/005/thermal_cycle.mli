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
  enabled_probes : string list;
  deadband : float;
}

type command =
  | Readings of (string * float) list
  | Tick
  | Start
  | Pause
  | Resume

type lifecycle = Inactive | Active | Completed

type substate = Ramp | Stabilization | Holding

type suspension_reason = Operator | Probes

type probe_snapshot = {
  probe : string;
  value : float option;
  last_tick : int option;
  recent : bool;
}

type snapshot = {
  tick : int;
  lifecycle : lifecycle;
  phase_index : int option;
  phase : phase option;
  substate : substate option;
  suspension_reasons : suspension_reason list;
  probes : probe_snapshot list;
  process_temperature : float option;
  reference : float option;
  stabilization_count : int;
  holding_count : int;
  heater : bool;
  fan : bool;
}

type event =
  | Started
  | Substate_changed of {
      phase_index : int;
      previous : substate option;
      current : substate option;
    }
  | Suspended of suspension_reason list
  | Resumed
  | Phase_completed of int * string
  | Cycle_completed

type t

(** Validates configuration and recipe. Phase indices are zero-based. *)
val create : config -> recipe -> (t, string) result

(** Pure, atomic transition: an error leaves the input state unchanged.
    Only Tick advances time. Pause/Resume are legal only while Active.
    Suspended/Resumed describe changes in overall suspension, not individual
    reasons. Reasons are ordered Operator, Probes. *)
val step : t -> command -> (t * snapshot * event list, string) result

val snapshot : t -> snapshot
