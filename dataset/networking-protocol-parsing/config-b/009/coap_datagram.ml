type option_field = {
  number : int;
  value : string;
}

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

type parse_error = {
  offset : int;
  reason : error_reason;
}

let parse data =
  let size = String.length data in
  let byte i = Char.code data.[i] in
  let error offset reason = Error { offset; reason } in
  if size < 4 then error size Incomplete_header
  else
    let first = byte 0 in
    let version = first lsr 6 in
    let message_type = (first lsr 4) land 3 in
    let token_length = first land 15 in
    if version <> 1 then error 0 (Unsupported_version version)
    else if token_length > 8 then error 0 (Invalid_token_length token_length)
    else if size - 4 < token_length then error size Incomplete_token
    else
      let code = byte 1 in
      let message_id = (byte 2 lsl 8) lor byte 3 in
      let token = String.sub data 4 token_length in
      let finish options payload =
        Ok { version; message_type; code; message_id; token;
             options = List.rev options; payload }
      in
      let decode_extended nibble pos incomplete =
        if nibble < 13 then Ok (nibble, pos)
        else if nibble = 13 then
          if pos >= size then error size incomplete
          else Ok (13 + byte pos, pos + 1)
        else if nibble = 14 then
          if size - pos < 2 then error size incomplete
          else Ok (269 + (byte pos lsl 8) + byte (pos + 1), pos + 2)
        else invalid_arg "decode_extended: reserved nibble"
      in
      let rec read_options pos previous acc =
        if pos = size then finish acc None
        else if byte pos = 255 then
          if pos + 1 = size then error pos Payload_marker_without_payload
          else finish acc (Some (String.sub data (pos + 1) (size - pos - 1)))
        else
          let header = byte pos in
          let delta_nibble = header lsr 4 in
          let length_nibble = header land 15 in
          if delta_nibble = 15 then error pos Reserved_option_delta
          else
            match decode_extended delta_nibble (pos + 1) Incomplete_option_delta with
            | Error e -> Error e
            | Ok (delta, after_delta) ->
                if length_nibble = 15 then error pos Reserved_option_length
                else
                  match decode_extended length_nibble after_delta Incomplete_option_length with
                  | Error e -> Error e
                  | Ok (length, value_pos) ->
                      if previous > max_int - delta then error pos Option_number_overflow
                      else if size - value_pos < length then error size Incomplete_option_value
                      else
                        let number = previous + delta in
                        let value = String.sub data value_pos length in
                        read_options (value_pos + length) number
                          ({ number; value } :: acc)
      in
      read_options (4 + token_length) 0 []
