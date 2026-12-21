(** All times and durations are expressed in milliseconds. *)

type config = {
  id : string;
  initial_level : bool;
  debounce_ms : int64;
}

type command =
  | Sample of { time : int64; id : string; level : bool }
  | Advance of { time : int64 }

type event = {
  id : string;
  level : bool;
  time : int64;
}

type pending = {
  level : bool;
  since : int64;
  (** [None] means the theoretical deadline exceeds [Int64.max_int]. *)
  deadline : int64 option;
}

type contact_snapshot = {
  id : string;
  confirmed_level : bool;
  observed_level : bool;
  pending : pending option;
}

type t

(** Creates a panel at time zero. Identifiers must be nonempty and unique,
    and durations must be strictly positive. *)
val create : config list -> (t, string) result

(** Processes a command atomically. On error, the input state is unchanged.
    Events are ordered by confirmation time and then identifier. *)
val step : t -> command -> ((t * event list), string) result

(** Returns contacts ordered by identifier. *)
val snapshot : t -> contact_snapshot list
