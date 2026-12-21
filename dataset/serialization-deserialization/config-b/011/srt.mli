(** Timestamps are expressed in milliseconds. *)
type subtitle = {
  start_ms : int;
  end_ms : int;
  text : string list;
}

type error = {
  line : int;
  message : string;
}

(** Parse an SRT document. Error lines are numbered starting at one. *)
val decode : string -> (subtitle list, error) result

(** Shift timestamps, discarding entries whose shifted end is negative and
    clamping negative starts to zero. Positive overflow saturates at max_int. *)
val shift : int -> subtitle list -> subtitle list

(** Serialize with LF line endings and consecutive indices starting at one.
    Raises [Invalid_argument] for negative or reversed intervals, empty text,
    or text lines containing a newline, carriage return, or an empty string. *)
val encode : subtitle list -> string
