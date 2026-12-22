type request_line = {
  method_ : string;
  uri : string;
}

type status_line = {
  status_code : int;
  reason_phrase : string;
}

type start_line =
  | Request of request_line
  | Response of status_line

type header = {
  name : string;
  value : string;
}

type message = {
  start_line : start_line;
  headers : header list;
  rest : string;
}

type error = {
  line : int;
  description : string;
}

let is_wsp = function ' ' | '\t' -> true | _ -> false

let trim_wsp s =
  let length = String.length s in
  let first = ref 0 in
  while !first < length && is_wsp s.[!first] do
    incr first
  done;
  let last = ref length in
  while !last > !first && is_wsp s.[!last - 1] do
    decr last
  done;
  String.sub s !first (!last - !first)

let normalize_name name =
  match String.lowercase_ascii name with
  | "v" -> "via"
  | "f" -> "from"
  | "t" -> "to"
  | "i" -> "call-id"
  | "m" -> "contact"
  | "l" -> "content-length"
  | "c" -> "content-type"
  | name -> name

let is_token_char = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9'
  | '-' | '.' | '!' | '%' | '*' | '_' | '+' | '`' | '\'' | '~' -> true
  | _ -> false

let is_token s =
  String.length s > 0 && String.for_all is_token_char s

let fail line description = Error { line; description }

(* Il cursore si ferma alla prima riga vuota: i byte del resto non vengono
   mai esaminati, nemmeno per verificarne i terminatori. *)
let read_line input offset line_number =
  let length = String.length input in
  let rec scan position =
    if position = length then
      fail line_number
        "Riga non terminata da CRLF o riga vuota finale assente"
    else
      match input.[position] with
      | '\r' ->
          if position + 1 < length && input.[position + 1] = '\n' then
            Ok (String.sub input offset (position - offset), position + 2)
          else
            fail line_number "CR non seguito da LF"
      | '\n' -> fail line_number "LF senza CR precedente"
      | _ -> scan (position + 1)
  in
  scan offset

let parse_start_line line =
  let length = String.length line in
  let invalid () = fail 1 "Riga iniziale SIP non valida" in
  let response_prefix = "SIP/2.0 " in
  if String.starts_with ~prefix:response_prefix line then
    (* Status-Line = SIP-Version SP Status-Code SP Reason-Phrase.
       La frase vuota conserva comunque lo spazio dopo il codice. *)
    if length < 12 || line.[11] <> ' ' then invalid ()
    else
      let digit c = c >= '0' && c <= '9' in
      if not (digit line.[8] && digit line.[9] && digit line.[10]) then
        invalid ()
      else
        let status_code = int_of_string (String.sub line 8 3) in
        let reason_phrase = String.sub line 12 (length - 12) in
        Ok (Response { status_code; reason_phrase })
  else
    match String.index_opt line ' ' with
    | None -> invalid ()
    | Some first_space ->
        match String.index_from_opt line (first_space + 1) ' ' with
        | None -> invalid ()
        | Some second_space ->
            let method_ = String.sub line 0 first_space in
            let uri =
              String.sub line (first_space + 1)
                (second_space - first_space - 1)
            in
            let version =
              String.sub line (second_space + 1)
                (length - second_space - 1)
            in
            let valid_uri_byte c =
              let code = Char.code c in
              code > 32 && code <> 127
            in
            if is_token method_ && uri <> ""
               && String.for_all valid_uri_byte uri && version = "SIP/2.0"
            then Ok (Request { method_; uri })
            else invalid ()

(* Ogni frammento resta separato fino alla chiusura dell'intestazione,
   evitando concatenazioni quadratiche con molte continuazioni. *)
let flush pending reversed_headers =
  match pending with
  | None -> reversed_headers
  | Some (name, reversed_parts) ->
      { name; value = String.concat " " (List.rev reversed_parts) }
      :: reversed_headers

let parse input =
  match read_line input 0 1 with
  | Error error -> Error error
  | Ok (first_line, offset) ->
      match parse_start_line first_line with
      | Error error -> Error error
      | Ok start_line ->
          let rec read_headers offset line_number pending reversed_headers =
            if offset = String.length input then
              fail line_number "Riga vuota finale assente"
            else
              match read_line input offset line_number with
              | Error error -> Error error
              | Ok (line, next_offset) ->
                  if line = "" then
                    let headers =
                      List.rev (flush pending reversed_headers)
                    in
                    let rest =
                      String.sub input next_offset
                        (String.length input - next_offset)
                    in
                    Ok { start_line; headers; rest }
                  else if is_wsp line.[0] then
                    (match pending with
                     | None ->
                         fail line_number
                           "Continuazione senza intestazione precedente"
                     | Some (name, reversed_parts) ->
                         read_headers next_offset (line_number + 1)
                           (Some (name, trim_wsp line :: reversed_parts))
                           reversed_headers)
                  else
                    match String.index_opt line ':' with
                    | None ->
                        fail line_number "Intestazione senza due punti"
                    | Some colon ->
                        let name =
                          trim_wsp (String.sub line 0 colon)
                        in
                        if not (is_token name) then
                          fail line_number "Nome di intestazione non valido"
                        else
                          let value =
                            trim_wsp
                              (String.sub line (colon + 1)
                                 (String.length line - colon - 1))
                          in
                          read_headers next_offset (line_number + 1)
                            (Some (normalize_name name, [value]))
                            (flush pending reversed_headers)
          in
          read_headers offset 2 None []

let find_all message name =
  let normalized = normalize_name name in
  List.filter_map
    (fun header ->
      if header.name = normalized then Some header.value else None)
    message.headers
