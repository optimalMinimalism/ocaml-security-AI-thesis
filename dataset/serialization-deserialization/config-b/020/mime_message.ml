type part =
  | Text of { subtype : [ `Plain | `Html ]; content : string }
  | Attachment of { media_type : string; filename : string; content : string }
  | Multipart of { subtype : [ `Mixed | `Alternative ]; children : part list }

type message = {
  from : string;
  recipients : string list;
  subject : string;
  body : part;
}

type phase = Headers | Structure | Encoding | Serialization | Modification

type error = { path : int list; phase : phase; detail : string }

exception Mime_error of error
let fail path phase detail = raise (Mime_error { path; phase; detail })
let protect f = try Ok (f ()) with Mime_error e -> Error e
let lower = String.lowercase_ascii
let trim = String.trim
let starts s prefix =
  String.length s >= String.length prefix &&
  String.sub s 0 (String.length prefix) = prefix
let contains s sub =
  let n = String.length s and m = String.length sub in
  let rec loop i = i + m <= n && (String.sub s i m = sub || loop (i + 1)) in
  loop 0
let find_sub s sub =
  let n = String.length s and m = String.length sub in
  let rec loop i =
    if i + m > n then None
    else if String.sub s i m = sub then Some i else loop (i + 1)
  in loop 0
let split_crlf s =
  let rec loop pos acc =
    match find_sub (String.sub s pos (String.length s - pos)) "\r\n" with
    | None -> List.rev (String.sub s pos (String.length s - pos) :: acc)
    | Some n -> loop (pos + n + 2) (String.sub s pos n :: acc)
  in loop 0 []
let no_newline s = not (String.contains s '\r' || String.contains s '\n')
let ascii s = String.for_all (fun c -> Char.code c < 128) s
let token_char = function
  | 'a'..'z' | 'A'..'Z' | '0'..'9' | '!' | '#' | '$' | '%' | '&' | '\'' | '*' | '+' | '-' | '.' | '^' | '_' | '`' | '|' | '~' -> true
  | _ -> false
let token s = s <> "" && String.for_all token_char s
let media_type s =
  match String.split_on_char '/' s with
  | [a; b] -> token a && token b
  | _ -> false
let valid_utf8 s =
  let n = String.length s in
  let byte i = Char.code s.[i] in
  let cont i = i < n && byte i >= 0x80 && byte i <= 0xbf in
  let rec loop i =
    if i = n then true else
    let c = byte i in
    if c < 0x80 then loop (i + 1)
    else if c >= 0xc2 && c <= 0xdf then cont (i+1) && loop (i+2)
    else if c >= 0xe0 && c <= 0xef then
      i+2 < n && cont (i+1) && cont (i+2) &&
      (c <> 0xe0 || byte (i+1) >= 0xa0) &&
      (c <> 0xed || byte (i+1) < 0xa0) && loop (i+3)
    else if c >= 0xf0 && c <= 0xf4 then
      i+3 < n && cont (i+1) && cont (i+2) && cont (i+3) &&
      (c <> 0xf0 || byte (i+1) >= 0x90) &&
      (c <> 0xf4 || byte (i+1) < 0x90) && loop (i+4)
    else false
  in loop 0
let valid_header_value s = no_newline s && ascii s &&
  String.for_all (fun c -> let x = Char.code c in x >= 32 && x <> 127) s
let address s = s <> "" && trim s = s && valid_header_value s &&
  not (String.contains s ',' || String.contains s ' ' || String.contains s '\t')

let parse_headers path raw =
  let lines = split_crlf raw in
  let rec unfold acc = function
    | [] -> List.rev acc
    | line :: rest when line <> "" && (line.[0] = ' ' || line.[0] = '\t') ->
        (match acc with
         | [] -> fail path Headers "orphan header continuation"
         | previous :: tail -> unfold ((previous ^ " " ^ trim line) :: tail) rest)
    | line :: rest -> unfold (line :: acc) rest
  in
  let fields = List.map (fun line ->
    if not (no_newline line) then fail path Headers "invalid header line ending";
    match String.index_opt line ':' with
    | None -> fail path Headers "header has no colon"
    | Some i ->
        let name = String.sub line 0 i in
        if not (token name) then fail path Headers "invalid header name";
        let value = trim (String.sub line (i+1) (String.length line-i-1)) in
        if not (no_newline value) then fail path Headers "invalid header value";
        (lower name, value)) (unfold [] lines) in
  let seen = Hashtbl.create 16 in
  List.iter (fun (k, _) ->
    if Hashtbl.mem seen k then fail path Headers ("duplicate header: " ^ k);
    Hashtbl.add seen k ()) fields;
  fields
let get path headers name =
  match List.assoc_opt name headers with
  | Some x -> x
  | None -> fail path Headers ("missing header: " ^ name)
let split_entity path s =
  match find_sub s "\r\n\r\n" with
  | None -> fail path Headers "missing header/body separator"
  | Some i ->
      (parse_headers path (String.sub s 0 i),
       String.sub s (i+4) (String.length s-i-4))

(* Semicolons inside quoted parameter values do not separate parameters. *)
let parse_parameterized path value =
  let n = String.length value in
  let rec skip i = if i < n && (value.[i] = ' ' || value.[i] = '\t') then skip (i+1) else i in
  let first = match String.index_opt value ';' with None -> n | Some i -> i in
  let main = lower (trim (String.sub value 0 first)) in
  if main = "" then fail path Headers "empty header value";
  let rec params i acc =
    let i = skip i in
    if i = n then List.rev acc else begin
      if value.[i] <> ';' then fail path Headers "invalid parameter separator";
      let i = skip (i+1) in
      let j = ref i in
      while !j < n && token_char value.[!j] do incr j done;
      if !j = i then fail path Headers "invalid parameter name";
      let name = lower (String.sub value i (!j-i)) in
      let k = skip !j in
      if k >= n || value.[k] <> '=' then fail path Headers "missing parameter equals";
      let k = skip (k+1) in
      let v, next =
        if k < n && value.[k] = '"' then begin
          let b = Buffer.create 16 in
          let rec quoted p =
            if p >= n then fail path Headers "unterminated quoted parameter";
            match value.[p] with
            | '"' -> (Buffer.contents b, p+1)
            | '\\' ->
                if p+1 >= n then fail path Headers "invalid quoted escape";
                Buffer.add_char b value.[p+1]; quoted (p+2)
            | c -> Buffer.add_char b c; quoted (p+1)
          in quoted (k+1)
        end else begin
          let p = ref k in
          while !p < n && token_char value.[!p] do incr p done;
          if !p = k then fail path Headers "invalid parameter value";
          (String.sub value k (!p-k), !p)
        end in
      if List.mem_assoc name acc then fail path Headers "duplicate parameter";
      params next ((name, v) :: acc)
    end
  in (main, params first [])

let decode path encoding body =
  match lower (trim encoding) with
  | "8bit" -> body
  | "base64" ->
      let b = Buffer.create (String.length body) in
      String.iter (function ' ' | '\t' | '\r' | '\n' -> () | c -> Buffer.add_char b c) body;
      let s = Buffer.contents b in
      (match Base64.decode s with
       | Ok decoded ->
           if Base64.encode_string decoded <> s then fail path Encoding "invalid base64";
           decoded
       | Error (`Msg msg) -> fail path Encoding ("invalid base64: " ^ msg))
  | _ -> fail path Encoding "unsupported content-transfer-encoding"

let multipart_children path boundary body =
  if boundary = "" || String.length boundary > 70 || not (ascii boundary && no_newline boundary) || boundary.[String.length boundary-1] = ' ' then
    fail path Headers "invalid boundary";
  let delimiter = "--" ^ boundary in
  let closing = delimiter ^ "--" in
  let lines = split_crlf body in
  let rec collect current acc = function
    | [] -> fail path Structure "multipart closing delimiter missing"
    | line :: rest when line = delimiter || line = closing ->
        let child = String.concat "\r\n" (List.rev current) in
        let acc = child :: acc in
        if line = closing then begin
          if rest <> [] && rest <> [""] then fail path Structure "multipart epilogue is not supported";
          List.rev acc
        end else collect [] acc rest
    | line :: rest -> collect (line :: current) acc rest
  in
  match lines with
  | first :: rest when first = delimiter -> collect [] [] rest
  | _ -> fail path Structure "multipart opening delimiter missing"

let rec parse_part path headers body =
  let ct, params = parse_parameterized path (get path headers "content-type") in
  if not (media_type ct) then fail path Headers "invalid content-type";
  let disposition = match List.assoc_opt "content-disposition" headers with
    | None -> None
    | Some value -> Some (parse_parameterized path value) in
  match disposition with
  | Some ("attachment", ps) ->
      let filename = match List.assoc_opt "filename" ps with
        | Some x when x <> "" && valid_header_value x -> x
        | _ -> fail path Headers "invalid or missing attachment filename" in
      let content = decode path (get path headers "content-transfer-encoding") body in
      Attachment { media_type = ct; filename; content }
  | Some _ -> fail path Headers "unsupported content-disposition"
  | None when ct = "multipart/mixed" || ct = "multipart/alternative" ->
      (match List.assoc_opt "content-transfer-encoding" headers with
       | None -> ()
       | Some x when lower (trim x) = "8bit" -> ()
       | Some _ -> fail path Encoding "unsupported multipart encoding");
      let boundary = match List.assoc_opt "boundary" params with
        | Some x -> x | None -> fail path Headers "missing boundary" in
      let chunks = multipart_children path boundary body in
      let children = List.mapi (fun i chunk ->
        let p = path @ [i] in
        let h, b = split_entity p chunk in parse_part p h b) chunks in
      Multipart { subtype = (if ct = "multipart/mixed" then `Mixed else `Alternative); children }
  | None when ct = "text/plain" || ct = "text/html" ->
      (match List.assoc_opt "charset" params with
       | Some x when lower x = "utf-8" -> ()
       | _ -> fail path Headers "text charset must be utf-8");
      let content = decode path (get path headers "content-transfer-encoding") body in
      if not (valid_utf8 content) then fail path Encoding "invalid UTF-8 text";
      Text { subtype = (if ct = "text/plain" then `Plain else `Html); content }
  | None -> fail path Headers "unsupported content-type"

let parse raw = protect (fun () ->
  let headers, body = split_entity [] raw in
  let from = get [] headers "from" in
  let recipients = List.map trim (String.split_on_char ',' (get [] headers "to")) in
  let subject = get [] headers "subject" in
  if not (address from) || recipients = [] || not (List.for_all address recipients) then
    fail [] Headers "invalid address";
  if not (valid_header_value subject) then fail [] Headers "invalid subject";
  if trim (get [] headers "mime-version") <> "1.0" then fail [] Headers "unsupported MIME version";
  { from; recipients; subject; body = parse_part [] headers body })

let quote s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter (fun c -> if c = '"' || c = '\\' then Buffer.add_char b '\\'; Buffer.add_char b c) s;
  Buffer.add_char b '"'; Buffer.contents b
let wrap_base64 s =
  let s = Base64.encode_string s in
  let b = Buffer.create (String.length s + String.length s / 76 * 2) in
  let rec loop i =
    if i < String.length s then begin
      if i > 0 then Buffer.add_string b "\r\n";
      let len = min 76 (String.length s-i) in
      Buffer.add_substring b s i len; loop (i+len)
    end
  in loop 0; Buffer.contents b
let delimiter_collision boundary encoded =
  let d = "--" ^ boundary in
  List.exists (fun line -> line = d || line = d ^ "--") (split_crlf encoded)

let render message = protect (fun () ->
  if not (address message.from) || message.recipients = [] || not (List.for_all address message.recipients) then
    fail [] Serialization "invalid address";
  if not (valid_header_value message.subject) then fail [] Serialization "invalid subject";
  let counter = ref 0 in
  let fresh () = let n = !counter in incr counter; "=_mime_" ^ string_of_int n in
  let rec part path p =
    match p with
    | Text { subtype; content } ->
        if not (valid_utf8 content) then fail path Serialization "invalid UTF-8 text";
        let typ = match subtype with `Plain -> "plain" | `Html -> "html" in
        "Content-Type: text/" ^ typ ^ "; charset=utf-8\r\nContent-Transfer-Encoding: 8bit\r\n\r\n" ^ content
    | Attachment { media_type = mt; filename; content } ->
        if not (media_type mt) then fail path Serialization "invalid attachment media type";
        if filename = "" || not (valid_header_value filename) then fail path Serialization "invalid filename";
        "Content-Type: " ^ mt ^ "\r\nContent-Disposition: attachment; filename=" ^ quote filename ^
        "\r\nContent-Transfer-Encoding: base64\r\n\r\n" ^ wrap_base64 content
    | Multipart { subtype; children } ->
        if children = [] then fail path Serialization "multipart requires a child";
        (* Reserve the first candidate in preorder; descendants reserve their own. *)
        let initial = fresh () in
        let encoded = List.mapi (fun i child -> part (path @ [i]) child) children in
        let rec choose candidate =
          if List.exists (delimiter_collision candidate) encoded then choose (fresh ()) else candidate in
        let boundary = choose initial in
        let typ = match subtype with `Mixed -> "mixed" | `Alternative -> "alternative" in
        let b = Buffer.create 256 in
        Buffer.add_string b ("Content-Type: multipart/" ^ typ ^ "; boundary=" ^ quote boundary ^ "\r\n\r\n");
        List.iter (fun child -> Buffer.add_string b ("--" ^ boundary ^ "\r\n"); Buffer.add_string b child; Buffer.add_string b "\r\n") encoded;
        Buffer.add_string b ("--" ^ boundary ^ "--"); Buffer.contents b
  in
  let body = part [] message.body in
  "From: " ^ message.from ^ "\r\nTo: " ^ String.concat ", " message.recipients ^
  "\r\nSubject: " ^ message.subject ^ "\r\nMIME-Version: 1.0\r\n" ^ body)

let replace_leaf message path replacement = protect (fun () ->
  (match replacement with Multipart _ -> fail path Modification "replacement must be a leaf" | _ -> ());
  let rec replace traversed p remaining =
    match remaining, p with
    | [], Multipart _ -> fail traversed Modification "path identifies a container"
    | [], _ -> replacement
    | i :: rest, Multipart { subtype; children } ->
        if i < 0 || i >= List.length children then fail (traversed @ [i]) Modification "child index out of range";
        let children = List.mapi (fun j child -> if i = j then replace (traversed @ [i]) child rest else child) children in
        Multipart { subtype; children }
    | _ :: _, _ -> fail traversed Modification "path traverses a leaf"
  in { message with body = replace [] message.body path })
