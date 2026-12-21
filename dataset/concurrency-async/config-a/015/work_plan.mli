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
  | Waiting_retry of int * string
  | Succeeded of string
  | Failed of string
  | Blocked of string
  | Cancelled

type event = { sequence : int; id : string; state : state; attempt : int option }
type summary = { id : string; state : state; attempts : int; result : string option; last_error : string option }
type handle

val start : max_parallel:int -> on_transition:(event -> unit) -> job list -> (handle, string) result
val snapshot : handle -> summary list
val cancel : handle -> unit
val await : handle -> summary list Lwt.t
