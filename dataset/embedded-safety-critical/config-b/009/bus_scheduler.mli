(** All times are in microseconds. The only required OCaml library is the
    standard library. *)

type request = {
  id : string;
  priority : int;
  release : int64;
  duration : int64;
  deadline : int64;
}

type command =
  | Submit of int64 * request
  | Cancel of int64 * string
  | Advance of int64

type event =
  | Started of string * int64
  | Completed of string * int64
  | Expired of string * int64
  | Cancelled of string * int64

type error =
  | Invalid_request of string
  | Reused_identifier of string
  | Regressive_time of { current : int64; requested : int64 }

type bus_state = Free | Busy

type snapshot = {
  time : int64;
  bus : bus_state;
  active : request option;
  waiting : request list;
}

type state

type step_output = {
  events : event list;
  cancelled : bool option;
}

val create : unit -> state

(** [step state command] returns a new state and its events. Errors leave the
    original state unchanged. A successful Cancel returns [Some true] or
    [Some false]; other commands return [None]. Autonomous events at the
    command timestamp are processed before the command itself. *)
val step : state -> command -> ((state * step_output), error) result

(** Waiting requests are returned in insertion order, including requests whose
    release time is in the future. *)
val snapshot : state -> snapshot
