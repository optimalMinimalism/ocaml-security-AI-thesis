(** Times are nonnegative milliseconds. Subtitle text contains at least one
    nonempty line; individual lines do not contain newline characters. *)
type subtitle = {
  start_ms : int;
  end_ms : int;
  text : string list;
}

type error = { line : int; message : string }

(** Parse SRT in document order. Error line numbers start at 1. *)
val decode : string -> (subtitle list, error) result

(** Shift times, dropping subtitles whose shifted end is strictly negative.
    Positive overflow is saturated at [max_int]. *)
val shift : int -> subtitle list -> subtitle list

(** Serialize valid subtitles with consecutive indices and LF line endings.
    Raises [Invalid_argument] for invalid subtitle values. *)
val encode : subtitle list -> string
