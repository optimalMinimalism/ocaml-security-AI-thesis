type t
type reservation
type error = Closed

(** [create ~capacity] creates a room. Raises [Invalid_argument] if
    [capacity] is not strictly positive. *)
val create : capacity:int -> t

(** [acquire room seats] requests [seats] places. Raises [Invalid_argument]
    unless [seats] is between one and the room's capacity. *)
val acquire : t -> int -> (reservation, error) result Lwt.t

(** Releases a reservation. Repeated releases have no effect. Raises
    [Invalid_argument] if the reservation belongs to another room. *)
val release : t -> reservation -> unit

(** Closes the room and rejects all pending requests. *)
val close : t -> unit

val available : t -> int
