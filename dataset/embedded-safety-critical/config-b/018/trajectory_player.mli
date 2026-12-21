(** A position reference player. All times are in milliseconds.

    Calls to [handle] and [sample] on the same player must have
    nondecreasing absolute timestamps. Positions supplied to [create] must
    be finite. *)

type point = { time : int64; position : float }

type status = Ready | Running | Paused | Finished

type command = Start | Pause | Resume | Restart

type error = Empty_trajectory | Invalid_times | Invalid_position

type t

(** The first relative time must be zero and subsequent times must be
    strictly increasing. *)
val create : point list -> (t, error) result

(** Apply a command at the supplied absolute timestamp. Completion is
    accounted for before the command is applied. *)
val handle : t -> command -> int64 -> unit

(** Return the position reference and current status. Sampling updates the
    status to [Finished] when the final relative time has been reached. *)
val sample : t -> int64 -> float * status
