(** A temporary cache for asynchronously loaded descriptions.

    All operations must run in the same Lwt domain. Callers are expected not
    to cancel the promises returned by [get]. *)
type t

(** [create ~ttl ~now ~load] creates a cache. [ttl] must be strictly
    positive, and [now] must be a nondecreasing clock measured in seconds.
    Raises [Invalid_argument] if [ttl] is not strictly positive. *)
val create :
  ttl:float -> now:(unit -> float) -> load:(string -> string Lwt.t) -> t

(** [get cache key] returns a valid cached description or shares a single
    in-progress load for [key]. Failed loads are not cached. *)
val get : t -> string -> string Lwt.t
