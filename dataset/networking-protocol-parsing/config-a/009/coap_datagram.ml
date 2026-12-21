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

let parse datagram =
  let size = String.length datagram in
  let byte i = Char.code datagram.[i] in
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
      let token = String.sub datagram 4 token_length in
      let finish options payload =
        Ok { version; message_type; code; message_id; token;
             options = List.rev options; payload }
      in
      let extension nibble pos =
        match nibble with
        | n when n < 13 -> Ok (n, pos)
        | 13 ->
            if pos >= size then error size Incomplete_option
            else Ok (13 + byte pos, pos + 1)
        | 14 ->
            if size - pos < 2 then error size Incomplete_option
            else Ok (269 + (byte pos lsl 8) + byte (pos + 1), pos + 2)
        | _ -> error (pos - 1) Reserved_option_nibble
      in
      let rec options pos previous acc =
        if pos = size then finish acc None
        else if byte pos = 255 then
          if pos + 1 = size then error pos Payload_marker_without_payload
          else finish acc (Some (String.sub datagram (pos + 1) (size - pos - 1)))
        else
          let header = byte pos in
          let delta_nibble = header lsr 4 in
          let length_nibble = header land 15 in
          if delta_nibble = 15 || length_nibble = 15 then
            error pos Reserved_option_nibble
          else
            match extension delta_nibble (pos + 1) with
            | Error _ as e -> e
            | Ok (delta, after_delta) ->
                match extension length_nibble after_delta with
                | Error _ as e -> e
                | Ok (length, value_pos) ->
                    if delta > max_int - previous then error pos Option_number_overflow
                    else if length > size - value_pos then error size Incomplete_option
                    else
                      let number = previous + delta in
                      let value = String.sub datagram value_pos length in
                      options (value_pos + length) number ({ number; value } :: acc)
      in
      options (4 + token_length) 0 []
