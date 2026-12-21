(** A hardware-independent event recorder. Only the OCaml standard library
    is required. Events must be supplied in acquisition order. *)

type sample = { timestamp_us : int64; value : float }

type event = Sample of sample | Trigger | Rearm

type recording = { before : sample list; after : sample list }

type state = Waiting | Collecting | Complete of recording

type t

(** [create ~n ~m] creates a recorder retaining at most [n] preceding and
    [m] subsequent samples. Raises [Invalid_argument] if either is not
    strictly positive. *)
val create : n:int -> m:int -> t

(** [handle recorder event] applies an event and returns the resulting state.
    A non-finite sample value raises [Invalid_argument] without changing the
    recorder. Trigger and sample events are ignored after completion. *)
val handle : t -> event -> state

(** Return the current state without changing the recorder. *)
val snapshot : t -> state
