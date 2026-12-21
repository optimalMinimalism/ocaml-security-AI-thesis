type measurement = {
  sensor_id : int;
  timestamp : int64;
  temperature : int option;
}

type error =
  | Invalid_sensor_id of int
  | Invalid_timestamp of int64
  | Invalid_temperature of int
  | Invalid_magic of { offset : int64; byte : int }
  | Invalid_version of { offset : int64; byte : int }
  | Timestamp_out_of_range of { offset : int64 }
  | Invalid_presence of { offset : int64; byte : int }
  | Incomplete_message of { offset : int64 }
  | Decoder_closed

(** Offsets are zero-based absolute byte positions. An incomplete message is
    reported at the end-of-stream position. *)
type decoder

val encode : measurement -> (bytes, error) result
val create_decoder : unit -> decoder
val feed : decoder -> bytes -> measurement list * error option
(** [feed] returns complete measurements preceding an error. Format errors are
    sticky until [finish]. After [finish], [feed] returns [Decoder_closed]. *)
val finish : decoder -> (unit, error) result
(** [finish] closes the decoder. Repeated calls return the original result. *)
