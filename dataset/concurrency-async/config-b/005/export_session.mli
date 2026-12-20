type item = { id : string; source : string }

type phase = Preparing | Paused | Stopping | Publishing | Finished

type item_state =
  | Pending
  | Running of { attempt : int }
  | Waiting_retry of { attempts : int; last_error : string }
  | Ready of string
  | Failed of string
  | Skipped

type outcome =
  | Publication_succeeded
  | Preparation_failed of string * string
  | Cancelled
  | Publication_failed of string

type snapshot = {
  phase : phase;
  items : (string * item_state) list;
}

type report = {
  outcome : outcome;
  published_reference : string option;
  items : (string * item_state) list;
}

type t

(** Starts scheduling immediately. Arguments must have positive parallelism and
    max_attempts, finite nonnegative retry_delay, and distinct item identifiers.
    Invalid arguments raise Invalid_argument before callbacks are invoked.
    All operations must run cooperatively in the same domain. *)
val start :
  parallelism:int ->
  max_attempts:int ->
  retry_delay:float ->
  prepare:(item -> string Lwt.t) ->
  publish:((string * string) list -> string Lwt.t) ->
  item list -> t

val pause : t -> unit
val resume : t -> unit
val cancel : t -> unit
val snapshot : t -> snapshot

(** Resolves once with a report, including callback exceptions as strings.
    Callers must not cancel the returned promise. *)
val await : t -> report Lwt.t
