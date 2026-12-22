type request = {
  method_ : string;
  uri : string;
  version : string;
}

type response = {
  version : string;
  status_code : int;
  reason_phrase : string;
}

type start_line =
  | Request of request
  | Response of response

type header = string * string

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
  let first = ref 0 in
  let last = ref (String.length s) in
  while !first < !last && is_wsp s.[!first] do incr first done;
  while !last > !first && is_wsp s.[!last - 1] do decr last done;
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

let parse_start_line s =
  let n = String.length s in
  let bad () = fail 1 "Riga iniziale SIP non valida" in
  let response_prefix = "SIP/2.0 " in
  if String.starts_with ~prefix:response_prefix s then
    if n < 11 then bad ()
    else
      let digit c = c >= '0' && c <= '9' in
      if not (digit s.[8] && digit s.[9] && digit s.[10]) then bad ()
      else if n > 11 && s.[11] <> ' ' then bad ()
      else
        let reason_phrase = if n = 11 then "" else String.sub s 12 (n - 12) in
        Ok (Response {
          version = "SIP/2.0";
          status_code = int_of_string (String.sub s 8 3);
          reason_phrase;
        })
  else
    match String.index_opt s ' ' with
    | None -> bad ()
    | Some first ->
        match String.index_from_opt s (first + 1) ' ' with
        | None -> bad ()
        | Some second ->
            let method_ = String.sub s 0 first in
            let uri = String.sub s (first + 1) (second - first - 1) in
            let version = String.sub s (second + 1) (n - second - 1) in
            let valid_uri_byte c =
              let code = Char.code c in
              code > 32 && code <> 127
            in
            if not (is_token method_) || uri = ""
               || not (String.for_all valid_uri_byte uri)
               || version <> "SIP/2.0"
            then bad ()
            else Ok (Request { method_; uri; version })

let parse input =
  let length = String.length input in
  let read_line line offset =
    let rec scan i =
      if i = length then
        fail line "Riga non terminata da CRLF o riga vuota finale assente"
      else
        match input.[i] with
        | '\r' ->
            if i + 1 < length && input.[i + 1] = '\n' then
              Ok (String.sub input offset (i - offset), i + 2)
            else fail line "CR non seguito da LF"
        | '\n' -> fail line "LF senza CR precedente"
        | _ -> scan (i + 1)
    in
    scan offset
  in
  let commit pending headers =
    match pending with
    | None -> headers
    | Some (name, reversed_parts) ->
        let value = trim_wsp (String.concat " " (List.rev reversed_parts)) in
        (name, value) :: headers
  in
  let rec read_headers start_line line offset pending headers =
    if offset = length then fail line "Riga vuota finale assente"
    else
      match read_line line offset with
      | Error error -> Error error
      | Ok (text, next) ->
          if text = "" then
            Ok {
              start_line;
              headers = List.rev (commit pending headers);
              rest = String.sub input next (length - next);
            }
          else if is_wsp text.[0] then
            (match pending with
             | None -> fail line "Continuazione senza intestazione precedente"
             | Some (name, parts) ->
                 read_headers start_line (line + 1) next
                   (Some (name, trim_wsp text :: parts)) headers)
          else
            match String.index_opt text ':' with
            | None -> fail line "Intestazione senza due punti"
            | Some colon ->
                let name = trim_wsp (String.sub text 0 colon) in
                if not (is_token name) then
                  fail line "Nome di intestazione non valido"
                else
                  let value = trim_wsp
                    (String.sub text (colon + 1) (String.length text - colon - 1))
                  in
                  read_headers start_line (line + 1) next
                    (Some (normalize_name name, [value])) (commit pending headers)
  in
  if length = 0 then fail 1 "Riga iniziale SIP assente"
  else
    match read_line 1 0 with
    | Error error -> Error error
    | Ok (text, next) ->
        match parse_start_line text with
        | Error error -> Error error
        | Ok start_line -> read_headers start_line 2 next None []

let find_all message name =
  let wanted = normalize_name name in
  List.filter_map
    (fun (name, value) -> if name = wanted then Some value else None)
    message.headers
