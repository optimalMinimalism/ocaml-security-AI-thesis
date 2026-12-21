type option_field = Delta | Length

type coap_option = {
  number : int;
  value : string;
}

type message = {
  version : int;
  typ : int;
  code : int;
  message_id : int;
  token : string;
  options : coap_option list;
  payload : string option;
}

type error_reason =
  | Incomplete_header of { available : int }
  | Unsupported_version of int
  | Invalid_token_length of int
  | Incomplete_token of { expected : int; available : int }
  | Incomplete_option_extension of {
      field : option_field;
      expected : int;
      available : int;
    }
  | Reserved_nibble of option_field
  | Incomplete_option_value of { expected : int; available : int }
  | Option_number_overflow
  | Payload_marker_without_payload

type parse_error = {
  offset : int;
  reason : error_reason;
}

exception Parse_failure of parse_error

let parse bytes =
  let size = String.length bytes in
  let fail offset reason = raise (Parse_failure { offset; reason }) in
  let byte i = Char.code bytes.[i] in
  let extension field nibble pos =
    let require expected =
      let available = size - pos in
      if available < expected then
        fail size
          (Incomplete_option_extension { field; expected; available })
    in
    match nibble with
    | 13 ->
        require 1;
        (13 + byte pos, pos + 1)
    | 14 ->
        require 2;
        (269 + (byte pos lsl 8) + byte (pos + 1), pos + 2)
    | n -> (n, pos)
  in
  try
    if size < 4 then fail size (Incomplete_header { available = size });
    let first = byte 0 in
    let version = first lsr 6 in
    if version <> 1 then fail 0 (Unsupported_version version);
    let typ = (first lsr 4) land 3 in
    let token_length = first land 15 in
    if token_length > 8 then fail 0 (Invalid_token_length token_length);
    let available = size - 4 in
    if available < token_length then
      fail size (Incomplete_token { expected = token_length; available });
    let code = byte 1 in
    let message_id = (byte 2 lsl 8) lor byte 3 in
    let token = String.sub bytes 4 token_length in
    let rec options pos previous reversed =
      if pos = size then (List.rev reversed, None)
      else
        let header = byte pos in
        if header = 255 then (
          if pos = size - 1 then fail pos Payload_marker_without_payload;
          (List.rev reversed, Some (String.sub bytes (pos + 1) (size - pos - 1)))
        ) else (
          let delta_nibble = header lsr 4 in
          let length_nibble = header land 15 in
          if delta_nibble = 15 then fail pos (Reserved_nibble Delta);
          if length_nibble = 15 then fail pos (Reserved_nibble Length);
          let delta, after_delta = extension Delta delta_nibble (pos + 1) in
          let length, value_pos = extension Length length_nibble after_delta in
          if delta > max_int - previous then fail pos Option_number_overflow;
          let number = previous + delta in
          let available = size - value_pos in
          if available < length then
            fail size (Incomplete_option_value { expected = length; available });
          let value = String.sub bytes value_pos length in
          options (value_pos + length) number ({ number; value } :: reversed)
        )
    in
    let options, payload = options (4 + token_length) 0 [] in
    Ok { version; typ; code; message_id; token; options; payload }
  with Parse_failure error -> Error error
