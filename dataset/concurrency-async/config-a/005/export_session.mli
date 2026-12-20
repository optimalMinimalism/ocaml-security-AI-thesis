type item = { id : string; source : string }

type phase = Preparing | Paused | Stopping | Publishing | Finished

type item_state =
  | Pending
  | Running of { attempt : int }
  | Waiting_retry of { attempts : int; last_error : string }
  | Ready of string
  | Failed of string
  | Skipped

type item_snapshot = { item : item; state : item_state }

type snapshot = { phase : phase; items : item_snapshot list }

type outcome =
  | Publication_succeeded
  | Preparation_failed of { id : string; error : string }
  | Cancelled
  | Publication_failed of string

type report = {
  outcome : outcome;
  published_reference : string option;
  items : item_snapshot list;
}

type t

(** Starts immediately. Invalid arguments raise [Invalid_argument].
    [retry_delay] must be finite and nonnegative; IDs must be distinct.
    All operations must run cooperatively in the same domain.
    Callback exceptions, including synchronous exceptions, become strings
    through [Printexc.to_string]. *)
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

(** Returns the final report. Callers must not cancel this promise. *)
val await : t -> report Lwt.t
