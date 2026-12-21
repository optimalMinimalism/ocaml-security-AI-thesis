type start_line =
  | Request of { meth : string; uri : string }
  | Response of { status_code : int; reason : string }

type header = { name : string; value : string }

type message = {
  start_line : start_line;
  headers : header list;
  remainder : string;
}

type error = { line : int; description : string }

let is_ws = function ' ' | '\t' -> true | _ -> false

let trim_ws s =
  let first = ref 0 and last = ref (String.length s) in
  while !first < !last && is_ws s.[!first] do incr first done;
  while !last > !first && is_ws s.[!last - 1] do decr last done;
  String.sub s !first (!last - !first)

let normalize_name name =
  match String.lowercase_ascii (trim_ws name) with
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

let valid_token s =
  String.length s > 0 && String.for_all is_token_char s

let valid_uri s =
  String.length s > 0 &&
  String.for_all (fun c -> let n = Char.code c in n > 32 && n <> 127) s

let parse_start s =
  let len = String.length s in
  if len >= 8 && String.sub s 0 8 = "SIP/2.0 " then
    if len >= 12 && s.[11] = ' ' &&
       (let digit c = c >= '0' && c <= '9' in
        digit s.[8] && digit s.[9] && digit s.[10]) then
      let status_code = int_of_string (String.sub s 8 3) in
      Some (Response { status_code; reason = String.sub s 12 (len - 12) })
    else None
  else
    match String.index_opt s ' ' with
    | None -> None
    | Some first ->
        match String.index_from_opt s (first + 1) ' ' with
        | None -> None
        | Some second ->
            let meth = String.sub s 0 first in
            let uri = String.sub s (first + 1) (second - first - 1) in
            let version = String.sub s (second + 1) (len - second - 1) in
            if valid_token meth && valid_uri uri && version = "SIP/2.0" then
              Some (Request { meth; uri })
            else None

let next_line s start =
  let len = String.length s in
  let rec scan i =
    if i + 1 >= len then None
    else if s.[i] = '\r' && s.[i + 1] = '\n' then
      Some (String.sub s start (i - start), i + 2)
    else scan (i + 1)
  in
  scan start

let parse input =
  let error line description = Error { line; description } in
  match next_line input 0 with
  | None -> error 1 "Riga iniziale incompleta o non terminata da CRLF"
  | Some (first, pos) ->
      match parse_start first with
      | None -> error 1 "Riga iniziale SIP non valida"
      | Some start_line ->
          let rec headers line pos current acc =
            match next_line input pos with
            | None -> error line "Manca la riga vuota finale terminata da CRLF"
            | Some (text, next) ->
                if text = "" then
                  let acc = match current with None -> acc | Some h -> h :: acc in
                  Ok { start_line; headers = List.rev acc;
                       remainder = String.sub input next (String.length input - next) }
                else if is_ws text.[0] then
                  (match current with
                   | None -> error line "Continuazione senza intestazione precedente"
                   | Some h ->
                       let h = { h with value = h.value ^ " " ^ trim_ws text } in
                       headers (line + 1) next (Some h) acc)
                else
                  match String.index_opt text ':' with
                  | None -> error line "Intestazione senza due punti"
                  | Some colon ->
                      let raw_name = String.sub text 0 colon in
                      let name = trim_ws raw_name in
                      if not (valid_token name) then
                        error line "Nome di intestazione non valido"
                      else
                        let value = trim_ws (String.sub text (colon + 1)
                                               (String.length text - colon - 1)) in
                        let acc = match current with None -> acc | Some h -> h :: acc in
                        headers (line + 1) next
                          (Some { name = normalize_name name; value }) acc
          in
          headers 2 pos None []

let find_all message name =
  let name = normalize_name name in
  List.filter_map
    (fun header -> if header.name = name then Some header.value else None)
    message.headers
