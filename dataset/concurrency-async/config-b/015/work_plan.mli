type job = {
  id : string;
  dependencies : string list;
  max_attempts : int;
  retry_delay_s : float;
  run : attempt:int -> inputs:(string * string) list -> (string, string) result Lwt.t;
}

type state =
  | Pending
  | Ready
  | Running of int
  | Waiting_retry of { attempt : int; error : string }
  | Succeeded of string
  | Failed of string
  | Blocked of { cause : string }
  | Cancelled

type transition = {
  sequence : int;
  job_id : string;
  previous : state;
  current : state;
  attempt : int option;
}

type entry = {
  id : string;
  state : state;
  attempts_started : int;
  result : string option;
  last_error : string option;
}

type summary = entry list

type handle

(** Validates the complete plan before starting any callback. The coordinator and
    all handle operations must be used on the same Lwt event loop. Initial
    Pending states do not generate events. *)
val start :
  max_parallel:int ->
  on_transition:(transition -> unit) ->
  job list ->
  (handle, string) result

val snapshot : handle -> entry list
val cancel : handle -> unit

(** Each call returns a protected view of the same eventual summary: cancelling
    one caller's promise does not cancel the execution or other awaiters. *)
val await : handle -> summary Lwt.t
