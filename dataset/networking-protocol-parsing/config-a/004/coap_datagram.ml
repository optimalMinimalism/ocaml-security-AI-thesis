type coap_option = {
  number : int;
  value : string;
}

type message = {
  version : int;
  message_type : int;
  code : int;
  message_id : int;
  token : string;
  options : coap_option list;
  payload : string option;
}

type option_field = Delta | Length

type error_reason =
  | Incomplete_header of { available : int }
  | Unsupported_version of int
  | Invalid_token_length of int
  | Incomplete_token of { expected : int; available : int }
  | Reserved_nibble of option_field
  | Incomplete_option_extension of {
      field : option_field;
      expected : int;
      available : int;
    }
  | Incomplete_option_value of { expected : int; available : int }
  | Option_number_overflow
  | Payload_marker_without_payload

type parse_error = {
  offset : int;
  reason : error_reason;
}

let ( let* ) result f =
  match result with
  | Ok value -> f value
  | Error error -> Error error

let error offset reason = Error { offset; reason }

let parse datagram =
  let size = String.length datagram in
  let byte offset = Char.code datagram.[offset] in
  let uint16 offset = (byte offset lsl 8) lor byte (offset + 1) in
  let decode_field field nibble position =
    match nibble with
    | 15 -> error position (Reserved_nibble field)
    | 13 | 14 ->
        let width = if nibble = 13 then 1 else 2 in
        let available = size - position in
        if available < width then
          error position
            (Incomplete_option_extension {
               field; expected = width; available;
             })
        else
          let value =
            if nibble = 13 then 13 + byte position
            else 269 + uint16 position
          in
          Ok (value, position + width)
    | value -> Ok (value, position)
  in
  let rec parse_options position previous reversed =
    if position = size then Ok (List.rev reversed, None)
    else
      let header = byte position in
      if header = 0xff then
        let payload_start = position + 1 in
        if payload_start = size then
          error position Payload_marker_without_payload
        else
          Ok (List.rev reversed,
              Some (String.sub datagram payload_start (size - payload_start)))
      else
        let delta_nibble = header lsr 4 in
        let length_nibble = header land 0x0f in
        if delta_nibble = 15 then error position (Reserved_nibble Delta)
        else if length_nibble = 15 then error position (Reserved_nibble Length)
        else
          let* delta, after_delta =
            decode_field Delta delta_nibble (position + 1)
          in
          let* length, value_start =
            decode_field Length length_nibble after_delta
          in
          if delta > max_int - previous then
            error position Option_number_overflow
          else
            let number = previous + delta in
            let available = size - value_start in
            if length > available then
              error value_start
                (Incomplete_option_value { expected = length; available })
            else
              let value = String.sub datagram value_start length in
              parse_options (value_start + length) number
                ({ number; value } :: reversed)
  in
  if size < 4 then error size (Incomplete_header { available = size })
  else
    let first = byte 0 in
    let version = first lsr 6 in
    let message_type = (first lsr 4) land 0x03 in
    let token_length = first land 0x0f in
    if version <> 1 then error 0 (Unsupported_version version)
    else if token_length > 8 then error 0 (Invalid_token_length token_length)
    else
      let available = size - 4 in
      if token_length > available then
        error 4 (Incomplete_token { expected = token_length; available })
      else
        let code = byte 1 in
        let message_id = uint16 2 in
        let token = String.sub datagram 4 token_length in
        let* options, payload = parse_options (4 + token_length) 0 [] in
        Ok { version; message_type; code; message_id; token; options; payload }
