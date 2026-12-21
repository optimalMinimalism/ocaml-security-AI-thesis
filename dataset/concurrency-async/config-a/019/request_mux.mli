type error = Timeout | Send_error of string | Closed

type t

val create : send:(int -> string -> (unit, string) result Lwt.t) -> t

(** [request t ~timeout payload] starts the timeout before invoking [send].
    [timeout] must be finite and strictly positive; otherwise it raises
    [Invalid_argument]. Calls must be made from the same Lwt event loop. *)
val request : t -> timeout:float -> string -> (string, error) result Lwt.t

val deliver : t -> int -> string -> unit
val close : t -> unit
