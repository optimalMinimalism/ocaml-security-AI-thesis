(** A CoAP option, preserving its absolute number and binary value. *)
type option_value = {
  number : int;
  value : string;
}

type message = {
  version : int;
  message_type : int;
  code : int;
  message_id : int;
  token : string;
  options : option_value list;
  payload : string option;
}

type error_reason =
  | Incomplete_header
  | Unsupported_version of int
  | Invalid_token_length of int
  | Incomplete_token
  | Incomplete_option
  | Reserved_option_nibble
  | Payload_marker_without_payload
  | Option_number_overflow

type parse_error = {
  offset : int;
  reason : error_reason;
}

(** [parse datagram] parses one complete CoAP UDP datagram. Error offsets are
    zero-based byte offsets; missing bytes are reported at the end of input. *)
val parse : string -> (message, parse_error) result
