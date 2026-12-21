(** A cooperative, single-domain export session. *)

type item = { id : string; source : string }

type phase = Preparing | Paused | Stopping | Publishing | Finished

type item_state =
  | Pending
  | Running of int
  | Waiting_retry of { attempts : int; error : string }
  | Ready of string
  | Failed of string
  | Skipped

type item_snapshot = { item : item; state : item_state }

type snapshot = { phase : phase; items : item_snapshot list }

type outcome =
  | Published of string
  | Preparation_failed of { id : string; error : string }
  | Cancelled
  | Publication_failed of string

type report = { outcome : outcome; items : item_snapshot list }

type t

(** [start] raises [Invalid_argument] for nonpositive limits, a negative or
    non-finite retry delay, or duplicate item identifiers. Work is scheduled
    cooperatively on the Lwt event loop. *)
val start :
  parallelism:int ->
  max_attempts:int ->
  retry_delay:float ->
  prepare:(item -> string Lwt.t) ->
  publish:((string * string) list -> string Lwt.t) ->
  item list ->
  t

val pause : t -> unit
val resume : t -> unit
val cancel : t -> unit
val snapshot : t -> snapshot
val await : t -> report Lwt.t
