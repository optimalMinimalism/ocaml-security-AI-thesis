type item = { id : string; source : string }

type phase = Preparing | Paused | Stopping | Publishing | Finished

type item_state =
  | Pending
  | Running of int
  | Waiting_retry of int * string
  | Ready of string
  | Failed of string
  | Skipped

type snapshot = { phase : phase; items : (string * item_state) list }

type outcome =
  | Published of string
  | Preparation_failed of string * string
  | Cancelled
  | Publication_failed of string

type report = { outcome : outcome; items : (string * item_state) list }

type t

val start : parallelism:int -> max_attempts:int -> retry_delay:float ->
  prepare:(item -> string Lwt.t) ->
  publish:((string * string) list -> string Lwt.t) -> item list -> t
val pause : t -> unit
val resume : t -> unit
val cancel : t -> unit
val snapshot : t -> snapshot
val await : t -> report Lwt.t
