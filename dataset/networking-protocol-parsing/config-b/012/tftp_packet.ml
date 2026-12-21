type option_pair = string * string

type request = {
  filename : string;
  mode : string;
  options : option_pair list;
}

type packet =
  | RRQ of request
  | WRQ of request
  | DATA of { block : int; data : string }
  | ACK of { block : int }
  | ERROR of { code : int; message : string }
  | OACK of option_pair list

type error = {
  offset : int;
  description : string;
}

let parse datagram =
  let length = String.length datagram in
  let fail offset description = Error { offset; description } in
  let read_u16 pos field =
    if length - pos < 2 then
      fail length ("Truncated " ^ field)
    else
      Ok ((Char.code datagram.[pos] lsl 8) lor Char.code datagram.[pos + 1])
  in
  let read_text pos field =
    match String.index_from_opt datagram pos '\000' with
    | None -> fail length ("Unterminated " ^ field)
    | Some stop ->
        Ok (String.sub datagram pos (stop - pos), stop + 1)
  in
  let read_options start =
    let rec loop pos acc =
      if pos = length then Ok (List.rev acc)
      else
        match read_text pos "option name" with
        | Error _ as err -> err
        | Ok (name, value_pos) ->
            if value_pos = length then
              fail value_pos "Missing option value"
            else
              match read_text value_pos "option value" with
              | Error _ as err -> err
              | Ok (value, next) ->
                  loop next ((String.lowercase_ascii name, value) :: acc)
    in
    loop start []
  in
  let read_request make =
    match read_text 2 "filename" with
    | Error _ as err -> err
    | Ok (filename, mode_pos) ->
        (match read_text mode_pos "mode" with
         | Error _ as err -> err
         | Ok (mode, options_pos) ->
             (match read_options options_pos with
              | Error _ as err -> err
              | Ok options ->
                  Ok (make { filename; mode = String.lowercase_ascii mode; options })))
  in
  match read_u16 0 "opcode" with
  | Error _ as err -> err
  | Ok 1 -> read_request (fun request -> RRQ request)
  | Ok 2 -> read_request (fun request -> WRQ request)
  | Ok 3 ->
      (match read_u16 2 "block number" with
       | Error _ as err -> err
       | Ok block -> Ok (DATA { block; data = String.sub datagram 4 (length - 4) }))
  | Ok 4 ->
      (match read_u16 2 "block number" with
       | Error _ as err -> err
       | Ok block ->
           if length <> 4 then fail 4 "Trailing bytes after ACK"
           else Ok (ACK { block }))
  | Ok 5 ->
      (match read_u16 2 "error code" with
       | Error _ as err -> err
       | Ok code ->
           (match read_text 4 "error message" with
            | Error _ as err -> err
            | Ok (message, next) ->
                if next <> length then fail next "Trailing bytes after error message"
                else Ok (ERROR { code; message })))
  | Ok 6 ->
      (match read_options 2 with
       | Error _ as err -> err
       | Ok [] -> fail 2 "OACK requires at least one option"
       | Ok options -> Ok (OACK options))
  | Ok opcode -> fail 0 (Printf.sprintf "Unknown opcode %d" opcode)
