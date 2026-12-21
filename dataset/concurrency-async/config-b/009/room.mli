type t
type reservation
type error = Closed

(** [create ~capacity] creates a room. Raises [Invalid_argument] if
    [capacity] is not strictly positive. *)
val create : capacity:int -> t

(** [acquire room n] requests [n] seats. Raises [Invalid_argument] if
    [n] is outside [1, capacity]. Waiting requests are served FIFO.
    Callers must not cancel the returned promise. *)
val acquire : t -> int -> (reservation, error) result Lwt.t

(** [release room reservation] releases a reservation at most once.
    Raises [Invalid_argument] if the reservation belongs to another room. *)
val release : t -> reservation -> unit

(** [close room] rejects pending and future requests. Existing reservations
    may still be released. Closing an already closed room has no effect. *)
val close : t -> unit

val available : t -> int
