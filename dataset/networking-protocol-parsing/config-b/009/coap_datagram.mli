(** A CoAP option. [value] is an arbitrary binary string. *)
type option_field = {
  number : int;
  value : string;
}

(** The token and payload are arbitrary binary strings. *)
type message = {
  version : int;
  message_type : int;
  code : int;
  message_id : int;
  token : string;
  options : option_field list;
  payload : string option;
}

type error_reason =
  | Incomplete_header
  | Unsupported_version of int
  | Invalid_token_length of int
  | Incomplete_token
  | Incomplete_option_delta
  | Incomplete_option_length
  | Incomplete_option_value
  | Reserved_option_delta
  | Reserved_option_length
  | Payload_marker_without_payload
  | Option_number_overflow

(** [offset] is a zero-based byte offset. For truncated input it points to
    the first unavailable byte; for an invalid field it points to the byte
    containing that field. *)
type parse_error = {
  offset : int;
  reason : error_reason;
}

val parse : string -> (message, parse_error) result
