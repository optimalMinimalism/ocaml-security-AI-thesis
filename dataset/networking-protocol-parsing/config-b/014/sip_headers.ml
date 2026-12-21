type start_line =
  | Request of { meth : string; uri : string }
  | Response of { status_code : int; reason : string }

type header = { name : string; value : string }

type message = {
  start_line : start_line;
  headers : header list;
  rest : string;
}

type error = { line : int; description : string }

let is_wsp = function ' ' | '\t' -> true | _ -> false

let trim_wsp s =
  let first = ref 0 in
  let last = ref (String.length s) in
  while !first < !last && is_wsp s.[!first] do incr first done;
  while !last > !first && is_wsp s.[!last - 1] do decr last done;
  String.sub s !first (!last - !first)

let normalize_name s =
  match String.lowercase_ascii s with
  | "v" -> "via"
  | "f" -> "from"
  | "t" -> "to"
  | "i" -> "call-id"
  | "m" -> "contact"
  | "l" -> "content-length"
  | "c" -> "content-type"
  | name -> name

let is_token_char = function
  | 'a'..'z' | 'A'..'Z' | '0'..'9'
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
       s.[8] >= '0' && s.[8] <= '9' &&
       s.[9] >= '0' && s.[9] <= '9' &&
       s.[10] >= '0' && s.[10] <= '9' then
      let status_code = (Char.code s.[8] - 48) * 100 +
                        (Char.code s.[9] - 48) * 10 +
                        Char.code s.[10] - 48 in
      Ok (Response { status_code; reason = String.sub s 12 (len - 12) })
    else Error "Riga di risposta SIP non valida"
  else
    match String.split_on_char ' ' s with
    | [meth; uri; "SIP/2.0"] when valid_token meth && valid_uri uri ->
        Ok (Request { meth; uri })
    | _ -> Error "Riga iniziale SIP non valida"

(* Una riga e il suo offset successivo, solo se termina con CRLF. *)
let read_line input pos =
  let len = String.length input in
  let rec scan i =
    if i >= len then None
    else if input.[i] = '\r' then
      if i + 1 < len && input.[i + 1] = '\n' then
        Some (String.sub input pos (i - pos), i + 2)
      else None
    else if input.[i] = '\n' then None
    else scan (i + 1)
  in
  scan pos

let parse input =
  match read_line input 0 with
  | None -> Error { line = 1; description = "Riga iniziale mancante o non terminata da CRLF" }
  | Some (first, pos) ->
      match parse_start first with
      | Error description -> Error { line = 1; description }
      | Ok start_line ->
          let rec headers pos line completed current =
            match read_line input pos with
            | None -> Error { line; description = "Riga vuota finale assente o riga non terminata da CRLF" }
            | Some (text, next) ->
                if text = "" then
                  let all = match current with None -> completed | Some h -> h :: completed in
                  Ok { start_line; headers = List.rev all;
                       rest = String.sub input next (String.length input - next) }
                else if is_wsp text.[0] then
                  (match current with
                   | None -> Error { line; description = "Continuazione senza intestazione precedente" }
                   | Some h ->
                       let value = h.value ^ " " ^ trim_wsp text in
                       headers next (line + 1) completed (Some { h with value }))
                else
                  match String.index_opt text ':' with
                  | None -> Error { line; description = "Intestazione senza due punti" }
                  | Some colon ->
                      let raw_name = trim_wsp (String.sub text 0 colon) in
                      if not (valid_token raw_name) then
                        Error { line; description = "Nome di intestazione non valido" }
                      else
                        let value = trim_wsp (String.sub text (colon + 1) (String.length text - colon - 1)) in
                        let completed = match current with None -> completed | Some h -> h :: completed in
                        let h = { name = normalize_name raw_name; value } in
                        headers next (line + 1) completed (Some h)
          in
          headers pos 2 [] None

let find_all message name =
  let name = normalize_name name in
  List.filter_map (fun h -> if h.name = name then Some h.value else None) message.headers
