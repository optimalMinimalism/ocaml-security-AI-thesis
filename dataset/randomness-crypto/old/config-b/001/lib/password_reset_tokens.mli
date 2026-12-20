(** In-memory storage for expiring password reset tokens. *)

type t
(** A token store. Each store has its own configured token lifetime. *)

type token_info = {
  user_id : string;
  created_at : float;
}
(** Data associated with a token. [created_at] is a Unix timestamp in seconds. *)

val create : max_age_seconds:float -> t
(** [create ~max_age_seconds] creates an empty store.

    @raise Invalid_argument if [max_age_seconds] is not finite and strictly
    positive. *)

val generate : t -> user_id:string -> string
(** [generate store ~user_id] creates, stores, and returns a new secure token.

    @raise Invalid_argument if [user_id] is empty. *)

val find : t -> token:string -> token_info option
(** [find store ~token] returns the token data when the token exists and has
    not expired. An expired token is removed and [None] is returned. *)

val find_user : t -> token:string -> string option
(** [find_user store ~token] returns the associated user identifier when the
    token exists and has not expired. *)

val is_valid : t -> token:string -> bool
(** [is_valid store ~token] reports whether the token exists and has not
    expired. *)

val invalidate : t -> token:string -> bool
(** [invalidate store ~token] removes a token. It returns [true] if the token
    existed, including when it had already expired. *)

val consume : t -> token:string -> string option
(** [consume store ~token] atomically validates and removes a token, returning
    its user identifier when valid. This is the preferred operation after a
    successful password reset. *)

val purge_expired : t -> int
(** [purge_expired store] removes all expired tokens and returns the number
    removed. *)
