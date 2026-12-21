(** Incremental parser for a UTF-8 SSE stream. Only the OCaml standard
    library is required. *)

type event = {
  data : string;
  event_type : string;
  last_event_id : string;
}

type snapshot = {
  last_event_id : string;
  retry : int64 option;
}

type t

val create : unit -> t
val feed : t -> string -> event list
(** Consume a fragment and return completed events in stream order. *)

val finish : t -> unit
(** End the stream, processing any final unterminated line but discarding
    any event not terminated by an empty line. Call exactly once. *)

val snapshot : t -> snapshot
