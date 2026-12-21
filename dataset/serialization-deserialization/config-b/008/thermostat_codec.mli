(** Binary thermostat measurement codec. No external dependencies are required. *)

type measurement = {
  sensor_id : int;
  timestamp : int64;
  temperature : int option;
}

type error =
  | Sensor_id_out_of_range of int
  | Negative_timestamp of int64
  | Temperature_out_of_range of int
  | Invalid_magic of { offset : int64; byte : int }
  | Invalid_version of { offset : int64; byte : int }
  | Invalid_timestamp of { offset : int64 }
  | Invalid_presence of { offset : int64; byte : int }
  | Incomplete_message of { offset : int64 }
  | Decoder_closed

(** Format errors carry the absolute zero-based offset of the offending byte.
    [Invalid_timestamp] points to the most significant timestamp byte.
    [Incomplete_message] points just past the last consumed byte. *)
val encode : measurement -> (bytes, error) result

type decoder

val create_decoder : unit -> decoder

(** Returns complete messages in stream order, including those preceding an
    error in the same fragment. After a format error, subsequent feeds return
    that error without consuming input. After [finish], feeds return
    [Decoder_closed]. Empty fragments are accepted. *)
val feed : decoder -> bytes -> measurement list * error option

(** Closes the decoder. Returns an existing format error, an incomplete-message
    error, or success. Repeated calls return the original result. *)
val finish : decoder -> (unit, error) result
