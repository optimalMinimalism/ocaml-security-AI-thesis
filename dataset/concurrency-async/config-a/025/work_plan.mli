(** All operations must run on the same Lwt event loop, not concurrently
    from multiple domains. The supplied plan is immutable. *)
type job = {
  id : string;
  dependencies : string list;
  max_attempts : int;
  retry_delay_s : float;
  run : attempt:int -> inputs:(string * string) list ->
    (string, string) result Lwt.t;
}

type state =
  | Pending
  | Ready of { next_attempt : int }
  | Running of { attempt : int }
  | Waiting_retry of { attempt : int; error : string }
  | Succeeded of { attempt : int; value : string }
  | Failed of { attempt : int; error : string }
  | Blocked of { dependency : string }
  | Cancelled of { attempts : int }

type entry = {
  id : string;
  state : state;
  attempts_started : int;
  result : string option;
  last_error : string option;
}

type transition = {
  sequence : int;
  id : string;
  previous : state;
  current : state;
  attempt : int option;
}

type plan_error =
  | Invalid_max_parallel of int
  | Duplicate_id of string
  | Unknown_dependency of { job : string; dependency : string }
  | Cycle of string list
  | Invalid_max_attempts of { job : string; value : int }
  | Invalid_retry_delay of { job : string; value : float }

val string_of_plan_error : plan_error -> string
val string_of_state : state -> string

type handle

(** Validation completes before any transition or job callback runs.
    Retry delays must be finite and nonnegative. The transition callback
    must return normally and must not call operations on this coordinator.
    Initial Pending assignments do not emit transitions.

    A callback that independently raises Lwt.Canceled requests cancellation
    of the whole plan, just like [cancel]. *)
val start :
  max_parallel:int ->
  on_transition:(transition -> unit) ->
  job list -> (handle, plan_error) result

(** Entries are returned in original plan order. *)
val snapshot : handle -> entry list

(** Idempotent. Terminal entries never change. Cleanup may still be running
    after this synchronous operation returns; use [await] to join it. *)
val cancel : handle -> unit

(** Resolves only after every entry is terminal and all started callbacks
    and retry timers have terminated, including cancellation cleanup.
    Each call observes the same summary. Cancelling an observer does not
    cancel the plan or other observers. *)
val await : handle -> entry list Lwt.t
