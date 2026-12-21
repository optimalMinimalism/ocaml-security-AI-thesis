(** A hardware-independent event recorder. Events must be supplied in acquisition
    order. Timestamps are in microseconds. Sample values must be finite. *)

type sample = { timestamp_us : int64; value : float }
type event = Sample of sample | Trigger | Rearm
type recording = { before : sample list; after : sample list }
type state = Waiting | Collecting | Complete of recording
type t

(** [create ~n ~m] creates a recorder. Both arguments must be positive. *)
val create : n:int -> m:int -> t

(** Process an event and return the resulting state. A non-finite sample raises
    [Invalid_argument], including when the recorder is complete. *)
val handle : t -> event -> state

(** Return the current state without changing the recorder. *)
val snapshot : t -> state
