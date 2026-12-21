type track = {
  id : string;
  title : string;
  duration : float;
}

type mode = Playing | Paused

type event =
  | Started of track
  | Finished of track
  | Skipped of track
  | Empty

type state = {
  mode : mode;
  current : track option;
  remaining : float option;
  waiting : track list;
}

type t

(** All operations and the synchronous event callback run on the same Lwt
    event loop. The callback must not raise or invoke player commands. *)
val create : on_event:(event -> unit) -> t

(** Rejects a non-positive or non-finite duration, or an ID previously
    enqueued on this player, with [Invalid_argument]. *)
val enqueue : t -> track -> unit
val pause : t -> unit
val resume : t -> unit
val skip : t -> unit
val snapshot : t -> state
