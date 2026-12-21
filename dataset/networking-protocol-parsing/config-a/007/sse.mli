(** Incremental parser for UTF-8 SSE streams. Only the OCaml standard library
    is required. *)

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
val finish : t -> unit
val snapshot : t -> snapshot
