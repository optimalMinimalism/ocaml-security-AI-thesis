type part =
  | Text_plain of string
  | Text_html of string
  | Attachment of { content_type : string; filename : string; data : string }
  | Alternative of part list
  | Mixed of part list

type message = { from : string; recipients : string list; subject : string; body : part }
type error = { path : int list; phase : string; detail : string }
exception Error of error
let fail path phase detail = raise (Error { path; phase; detail })
let protect f = try Ok (f ()) with Error e -> Error e
let lower = String.lowercase_ascii
let trim = String.trim
let starts s p = String.length s >= String.length p && String.sub s 0 (String.length p) = p
let ends s p = let n = String.length s and m = String.length p in n >= m && String.sub s (n-m) m = p
let split_crlf s =
  let rec loop start i acc =
    if i = String.length s then List.rev (String.sub s start (i-start) :: acc)
    else if s.[i] = '\r' && i+1 < String.length s && s.[i+1] = '\n' then
      loop (i+2) (i+2) (String.sub s start (i-start) :: acc)
    else loop start (i+1) acc
  in loop 0 0 []
let valid_crlf s =
  let rec loop i =
    i = String.length s ||
    match s.[i] with
    | '\r' -> i+1 < String.length s && s.[i+1] = '\n' && loop (i+2)
    | '\n' -> false
    | _ -> loop (i+1)
  in loop 0
let header_value s =
  String.for_all (fun c -> let x = Char.code c in x >= 32 && x <= 126) s
let token s = s <> "" && String.for_all (fun c ->
  let x = Char.code c in x > 32 && x < 127 && not (String.contains "()<>@,;:\\\"/[]?=" c)) s
let media_type s = match String.split_on_char '/' s with [a;b] -> token a && token b | _ -> false
let parse_headers path lines =
  let rec unfold acc = function
    | [] -> List.rev acc
    | l::rest when l <> "" && (l.[0] = ' ' || l.[0] = '\t') ->
        (match acc with [] -> fail path "headers" "orphan continuation" | h::t -> unfold ((h ^ " " ^ trim l)::t) rest)
    | l::rest -> unfold (l::acc) rest
  in
  List.map (fun line -> match String.index_opt line ':' with
    | None -> fail path "headers" "header without colon"
    | Some i ->
        let name = String.sub line 0 i and value = trim (String.sub line (i+1) (String.length line-i-1)) in
        if not (token name) || not (header_value value) then fail path "headers" "invalid header";
        (lower name, value)) (unfold [] lines)
let get path name headers =
  match List.filter_map (fun (k,v) -> if k = name then Some v else None) headers with
  | [v] -> v
  | [] -> fail path "headers" ("missing " ^ name)
  | _ -> fail path "headers" ("duplicate " ^ name)
let optional path name headers default =
  match List.filter_map (fun (k,v) -> if k = name then Some v else None) headers with
  | [] -> default | [v] -> v | _ -> fail path "headers" ("duplicate " ^ name)
let parameters path s =
  let n = String.length s in
  let rec skip i = if i < n && (s.[i] = ' ' || s.[i] = '\t') then skip (i+1) else i in
  let first = match String.index_opt s ';' with None -> n | Some i -> i in
  let main = lower (trim (String.sub s 0 first)) in
  let rec loop i acc =
    let i = skip i in
    if i = n then (main, List.rev acc) else if s.[i] <> ';' then fail path "headers" "invalid parameter separator" else
    let i = skip (i+1) in
    let rec name_end j = if j < n && s.[j] <> '=' && s.[j] <> ';' then name_end (j+1) else j in
    let j = name_end i in
    let name = lower (trim (String.sub s i (j-i))) in
    if not (token name) || j = n || s.[j] <> '=' then fail path "headers" "invalid parameter";
    let k = skip (j+1) in
    let value, next =
      if k < n && s.[k] = '"' then (
        let b = Buffer.create 16 in
        let rec quoted p =
          if p >= n then fail path "headers" "unterminated quoted parameter";
          match s.[p] with
          | '"' -> (Buffer.contents b, p+1)
          | '\\' -> if p+1 >= n then fail path "headers" "invalid quoted escape" else (Buffer.add_char b s.[p+1]; quoted (p+2))
          | c -> Buffer.add_char b c; quoted (p+1)
        in quoted (k+1))
      else let rec stop p = if p < n && s.[p] <> ';' then stop (p+1) else p in
        let p = stop k in let v = trim (String.sub s k (p-k)) in
        if not (token v) then fail path "headers" "invalid parameter value"; (v,p)
    in
    if List.mem_assoc name acc then fail path "headers" "duplicate parameter";
    loop next ((name,value)::acc)
  in loop first []
let param path name xs = match List.assoc_opt name xs with Some x -> x | None -> fail path "headers" ("missing parameter " ^ name)
let split_entity path s =
  let lines = split_crlf s in
  let rec go acc = function
    | [] -> fail path "headers" "missing header/body separator"
    | ""::rest -> (parse_headers path (List.rev acc), String.concat "\r\n" rest)
    | x::rest -> go (x::acc) rest
  in go [] lines
let decode path encoding body =
  match lower (trim encoding) with
  | "8bit" -> body
  | "base64" ->
      let b = Buffer.create (String.length body) in
      String.iter (fun c -> if c <> '\r' && c <> '\n' && c <> ' ' && c <> '\t' then Buffer.add_char b c) body;
      (match Base64.decode (Buffer.contents b) with Ok s -> s | Error (`Msg m) -> fail path "decode" m)
  | _ -> fail path "decode" "unsupported content-transfer-encoding"
let boundary_ok s =
  let n = String.length s in n > 0 && n <= 70 && s.[n-1] <> ' ' &&
  String.for_all (fun c -> let x = Char.code c in x >= 32 && x <= 126) s
let multipart_children path boundary body =
  if not (boundary_ok boundary) then fail path "headers" "invalid boundary";
  let marker = "--" ^ boundary in
  let lines = split_crlf body in
  let rec parts current acc = function
    | [] -> fail path "multipart" "missing closing boundary"
    | line::rest when line = marker || line = marker ^ "--" ->
        let child = String.concat "\r\n" (List.rev current) in
        let acc = child::acc in
        if line = marker then parts [] acc rest
        else if rest <> [] && rest <> [""] then fail path "multipart" "unexpected epilogue"
        else List.rev acc
    | line::rest -> parts (line::current) acc rest
  in match lines with
  | line::rest when line = marker -> parts [] [] rest
  | _ -> fail path "multipart" "missing opening boundary"
let rec parse_part path headers body =
  let ct, params = parameters path (get path "content-type" headers) in
  let disposition = optional path "content-disposition" headers "" in
  let disp, dp = if disposition = "" then ("",[]) else parameters path disposition in
  if disp = "attachment" then (
    if not (media_type ct) then fail path "headers" "invalid attachment content type";
    let filename = param path "filename" dp in
    if filename = "" then fail path "headers" "empty filename";
    Attachment { content_type = ct; filename; data = decode path (optional path "content-transfer-encoding" headers "8bit") body })
  else if disp <> "" && disp <> "inline" then fail path "headers" "unsupported disposition"
  else if ct = "multipart/mixed" || ct = "multipart/alternative" then (
    let encoding = lower (optional path "content-transfer-encoding" headers "8bit") in
    if encoding <> "8bit" then fail path "decode" "unsupported multipart encoding";
    let raw = multipart_children path (param path "boundary" params) body in
    let children = List.mapi (fun i s -> let p = path @ [i] in let h,b = split_entity p s in parse_part p h b) raw in
    if ct = "multipart/mixed" then Mixed children else Alternative children)
  else if ct = "text/plain" || ct = "text/html" then (
    if lower (param path "charset" params) <> "utf-8" then fail path "headers" "unsupported charset";
    let data = decode path (optional path "content-transfer-encoding" headers "8bit") body in
    if ct = "text/plain" then Text_plain data else Text_html data)
  else fail path "headers" "unsupported content type"
let parse s = protect (fun () ->
  if not (valid_crlf s) then fail [] "headers" "expected CRLF line endings";
  let h,b = split_entity [] s in
  let from = get [] "from" h and subject = get [] "subject" h in
  let recipients = List.map trim (String.split_on_char ',' (get [] "to" h)) in
  if from = "" || String.contains from ',' || List.exists ((=) "") recipients then fail [] "headers" "invalid addresses";
  if get [] "mime-version" h <> "1.0" then fail [] "headers" "unsupported MIME version";
  { from; recipients; subject; body = parse_part [] h b })
let quote s =
  let b = Buffer.create (String.length s + 2) in Buffer.add_char b '"';
  String.iter (fun c -> if c = '"' || c = '\\' then Buffer.add_char b '\\'; Buffer.add_char b c) s;
  Buffer.add_char b '"'; Buffer.contents b
let wrap s =
  let b = Buffer.create (String.length s + 16) in
  let rec go i = if i < String.length s then (if i > 0 then Buffer.add_string b "\r\n"; let n = min 76 (String.length s-i) in Buffer.add_substring b s i n; go (i+n)) in
  go 0; Buffer.contents b
let delimiter_collision boundary s =
  let marker = "--" ^ boundary in
  List.exists (fun line -> line = marker || line = marker ^ "--" || starts line (marker ^ " ") || starts line (marker ^ "\t") || starts line (marker ^ "-- ") || starts line (marker ^ "--\t")) (split_crlf s)
let render msg = protect (fun () ->
  let safe_address s = s <> "" && header_value s && not (String.contains s ',') in
  if not (safe_address msg.from) || msg.recipients = [] || not (List.for_all safe_address msg.recipients) || not (header_value msg.subject) then fail [] "render" "invalid message headers";
  let counter = ref 0 in
  let rec part path p =
    match p with
    | Text_plain s | Text_html s ->
        if not (valid_crlf s) then fail path "render" "text requires CRLF line endings";
        let ct = match p with Text_plain _ -> "text/plain" | _ -> "text/html" in
        "Content-Type: " ^ ct ^ "; charset=utf-8\r\nContent-Transfer-Encoding: 8bit\r\n\r\n" ^ s
    | Attachment {content_type; filename; data} ->
        if not (media_type content_type) || filename = "" || not (header_value filename) then fail path "render" "invalid attachment metadata";
        "Content-Type: " ^ content_type ^ "\r\nContent-Disposition: attachment; filename=" ^ quote filename ^ "\r\nContent-Transfer-Encoding: base64\r\n\r\n" ^ wrap (Base64.encode_string data)
    | Mixed children | Alternative children ->
        if children = [] then fail path "render" "empty multipart";
        let ct = match p with Mixed _ -> "multipart/mixed" | _ -> "multipart/alternative" in
        let id = !counter in incr counter;
        let encoded = List.mapi (fun i child -> part (path @ [i]) child) children in
        let rec choose k =
          let candidate = Printf.sprintf "mime_boundary_%d_%d" id k in
          if List.exists (delimiter_collision candidate) encoded then choose (k+1) else candidate
        in
        let boundary = choose 0 in
        "Content-Type: " ^ ct ^ "; boundary=" ^ quote boundary ^ "\r\n\r\n" ^
        String.concat "" (List.map (fun s -> "--" ^ boundary ^ "\r\n" ^ s ^ "\r\n") encoded) ^ "--" ^ boundary ^ "--"
  in
  "From: " ^ msg.from ^ "\r\nTo: " ^ String.concat ", " msg.recipients ^ "\r\nSubject: " ^ msg.subject ^ "\r\nMIME-Version: 1.0\r\n" ^ part [] msg.body)
let replace_leaf msg path replacement = protect (fun () ->
  (match replacement with Mixed _ | Alternative _ -> fail path "replace" "replacement must be a leaf" | _ -> ());
  let rec update prefix p indices = match indices, p with
    | [], (Mixed _ | Alternative _) -> fail prefix "replace" "path identifies a container"
    | [], _ -> replacement
    | i::rest, (Mixed children | Alternative children) ->
        if i < 0 || i >= List.length children then fail (prefix @ [i]) "replace" "child does not exist";
        let children = List.mapi (fun j child -> if i = j then update (prefix @ [i]) child rest else child) children in
        (match p with Mixed _ -> Mixed children | _ -> Alternative children)
    | _::_, _ -> fail prefix "replace" "path descends through a leaf"
  in { msg with body = update [] msg.body path })
