(** An in-memory store for password reset tokens. *)

type t

(** [create ()] returns an empty, thread-safe token store. *)
val create : unit -> t

(** [issue store ~user_id ~ttl_seconds] creates and stores a new token.
    [ttl_seconds] must be strictly positive; otherwise [Invalid_argument] is
    raised. The returned token contains 256 bits of operating-system-provided
    randomness and is encoded as 64 lowercase hexadecimal characters. *)
val issue : t -> user_id:string -> ttl_seconds:int -> string

(** [find_valid store token] returns the associated user identifier when the
    token exists and has not expired. An expired token is removed as part of
    the lookup. *)
val find_valid : t -> string -> string option

(** [is_valid store token] is [true] exactly when [find_valid store token]
    would return an identifier. *)
val is_valid : t -> string -> bool

(** [invalidate store token] removes [token]. It returns [true] when the token
    existed, including when it had already expired, and [false] otherwise. *)
val invalidate : t -> string -> bool
