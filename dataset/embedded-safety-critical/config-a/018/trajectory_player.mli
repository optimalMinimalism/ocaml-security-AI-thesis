(** A position reference player. All times are in milliseconds. Calls to
    [handle] and [sample] must use nondecreasing absolute times. Positions
    supplied to [create] must be finite. *)

type point = { time_ms : int64; position : float }

type command = Start | Pause | Resume | Restart

type state = Ready | Running | Paused | Finished

type error = Empty_trajectory | Invalid_times

type t

(** The first relative time must be zero and subsequent times must be
    strictly increasing. *)
val create : point list -> (t, error) result

(** Apply a command at the supplied absolute time. Commands that are not
    applicable to the current state have no effect. *)
val handle : t -> command -> int64 -> unit

(** Return the position reference and current state at the supplied time. *)
val sample : t -> int64 -> float * state
