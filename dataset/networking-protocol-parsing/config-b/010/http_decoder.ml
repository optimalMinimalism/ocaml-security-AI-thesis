type request_method = Head | Other

type event =
  | Headers of int * int * string * (string * string) list
  | Body of int * string
  | Trailers of int * (string * string) list
  | End_response of int
  | Error of int64 * string

type phase =
  | Status
  | Fields of int * string * (string * string) list
  | Fixed of int64
  | Close_body
  | Chunk_size
  | Chunk_data of int64
  | Chunk_cr
  | Chunk_lf
  | Trailer_fields of (string * string) list

type t = {
  mutable methods : request_method list;
  mutable index : int;
  mutable phase : phase;
  mutable offset : int64;
  line : Buffer.t;
  mutable line_cr : bool;
  mutable line_start : int64;
  mutable terminal : bool;
}

let create methods =
  if methods = [] then invalid_arg "create: empty request list";
  { methods; index = 0; phase = Status; offset = 0L;
    line = Buffer.create 128; line_cr = false; line_start = 0L;
    terminal = false }

let is_digit c = c >= '0' && c <= '9'
let is_token = function
  | 'a'..'z' | 'A'..'Z' | '0'..'9'
  | '!' | '#' | '$' | '%' | '&' | '\'' | '*' | '+' | '-' | '.'
  | '^' | '_' | '`' | '|' | '~' -> true
  | _ -> false

let all p s =
  let rec loop i = i = String.length s || (p s.[i] && loop (i + 1)) in
  loop 0

let trim_ows s =
  let white = function ' ' | '\t' -> true | _ -> false in
  let a = ref 0 and b = ref (String.length s) in
  while !a < !b && white s.[!a] do incr a done;
  while !b > !a && white s.[!b - 1] do decr b done;
  String.sub s !a (!b - !a)

let valid_value s =
  all (fun c -> let n = Char.code c in c = '\t' || n >= 32 && n <> 127) s

let parse_field s =
  match String.index_opt s ':' with
  | None -> None
  | Some i ->
      let name = String.sub s 0 i in
      let value = String.sub s (i + 1) (String.length s - i - 1) in
      if i = 0 || not (all is_token name) || not (valid_value value)
      then None else Some (name, trim_ows value)

let parse_status s =
  let n = String.length s in
  if n < 13 || String.sub s 0 9 <> "HTTP/1.1 " ||
     not (is_digit s.[9] && is_digit s.[10] && is_digit s.[11]) ||
     s.[12] <> ' ' then None
  else
    let code = (Char.code s.[9] - 48) * 100 +
               (Char.code s.[10] - 48) * 10 + Char.code s.[11] - 48 in
    let reason = String.sub s 13 (n - 13) in
    if code < 100 || code > 599 || not (valid_value reason) then None
    else Some (code, reason)

let parse_number base digit s =
  if s = "" then None else
  let limit = Int64.of_int base in
  let rec loop i acc =
    if i = String.length s then Some acc else
    match digit s.[i] with
    | None -> None
    | Some d ->
        let d = Int64.of_int d in
        if Int64.compare acc (Int64.div (Int64.sub Int64.max_int d) limit) > 0
        then None
        else loop (i + 1) (Int64.add (Int64.mul acc limit) d)
  in loop 0 0L

let decimal c = if is_digit c then Some (Char.code c - 48) else None
let hex = function
  | '0'..'9' as c -> Some (Char.code c - Char.code '0')
  | 'a'..'f' as c -> Some (10 + Char.code c - Char.code 'a')
  | 'A'..'F' as c -> Some (10 + Char.code c - Char.code 'A')
  | _ -> None

let values name fields =
  List.filter_map (fun (n, v) ->
    if String.lowercase_ascii n = name then Some v else None) fields

let feed t input =
  if t.terminal then [] else begin
    let events = ref [] in
    let emit e = events := e :: !events in
    let fail at reason = t.terminal <- true; emit (Error (at, reason)) in
    let complete () =
      emit (End_response t.index);
      (match t.methods with _ :: rest -> t.methods <- rest | [] -> ());
      t.index <- t.index + 1;
      t.phase <- Status
    in
    let handle_line line =
      match t.phase with
      | Status ->
          (match parse_status line with
           | None -> fail t.line_start "invalid status line"
           | Some (101, _) -> fail t.line_start "protocol switching is unsupported"
           | Some (code, reason) -> t.phase <- Fields (code, reason, []))
      | Fields (code, reason, rev_fields) ->
          if line <> "" then
            (match parse_field line with
             | None -> fail t.line_start "invalid header field"
             | Some field -> t.phase <- Fields (code, reason, field :: rev_fields))
          else begin
            let fields = List.rev rev_fields in
            emit (Headers (t.index, code, reason, fields));
            if code < 200 then t.phase <- Status
            else if List.hd t.methods = Head || code = 204 || code = 304 then
              complete ()
            else
              match values "transfer-encoding" fields with
              | _ :: _ :: _ -> fail t.line_start "repeated transfer-encoding"
              | [v] ->
                  if String.lowercase_ascii v = "chunked" then t.phase <- Chunk_size
                  else fail t.line_start "unsupported transfer-encoding"
              | [] ->
                  (match values "content-length" fields with
                   | [] -> t.phase <- Close_body
                   | [v] ->
                       (match parse_number 10 decimal v with
                        | None -> fail t.line_start "invalid content-length"
                        | Some 0L -> complete ()
                        | Some n -> t.phase <- Fixed n)
                   | _ -> fail t.line_start "repeated content-length")
          end
      | Chunk_size ->
          let size = match String.index_opt line ';' with
            | None -> line
            | Some i -> String.sub line 0 i in
          (match parse_number 16 hex size with
           | None -> fail t.line_start "invalid chunk size"
           | Some 0L -> t.phase <- Trailer_fields []
           | Some n -> t.phase <- Chunk_data n)
      | Trailer_fields rev_fields ->
          if line = "" then begin
            emit (Trailers (t.index, List.rev rev_fields)); complete ()
          end else
            (match parse_field line with
             | None -> fail t.line_start "invalid trailer field"
             | Some field -> t.phase <- Trailer_fields (field :: rev_fields))
      | _ -> assert false
    in
    let len = String.length input in
    let pos = ref 0 in
    let consume n = pos := !pos + n; t.offset <- Int64.add t.offset (Int64.of_int n) in
    while !pos < len && not t.terminal do
      if t.methods = [] then fail t.offset "bytes after final response"
      else match t.phase with
      | Fixed remaining | Chunk_data remaining ->
          let available = len - !pos in
          let n = if Int64.compare remaining (Int64.of_int available) < 0
            then Int64.to_int remaining else available in
          emit (Body (t.index, String.sub input !pos n));
          consume n;
          let left = Int64.sub remaining (Int64.of_int n) in
          (match t.phase with
           | Fixed _ -> if left = 0L then complete () else t.phase <- Fixed left
           | Chunk_data _ -> if left = 0L then t.phase <- Chunk_cr else t.phase <- Chunk_data left
           | _ -> assert false)
      | Close_body ->
          let n = len - !pos in
          emit (Body (t.index, String.sub input !pos n)); consume n
      | Chunk_cr ->
          if input.[!pos] <> '\r' then fail t.offset "expected CR after chunk data"
          else (consume 1; t.phase <- Chunk_lf)
      | Chunk_lf ->
          if input.[!pos] <> '\n' then fail t.offset "expected LF after chunk data"
          else (consume 1; t.phase <- Chunk_size)
      | Status | Fields _ | Chunk_size | Trailer_fields _ ->
          let c = input.[!pos] in
          if t.line_cr then begin
            if c <> '\n' then fail t.offset "expected LF after CR"
            else begin
              consume 1;
              t.line_cr <- false;
              let line = Buffer.contents t.line in
              Buffer.clear t.line;
              handle_line line;
              t.line_start <- t.offset
            end
          end else if c = '\r' then (consume 1; t.line_cr <- true)
          else if c = '\n' then fail t.offset "bare LF in line"
          else (Buffer.add_char t.line c; consume 1)
    done;
    List.rev !events
  end

let finish t =
  if t.terminal then [] else begin
    t.terminal <- true;
    match t.phase with
    | Close_body ->
        let index = t.index in
        (match t.methods with
         | _ :: [] -> [End_response index]
         | _ :: _ -> [End_response index; Error (t.offset, "requests remain without responses")]
         | [] -> assert false)
    | Status when not t.line_cr && Buffer.length t.line = 0 ->
        if t.methods = [] then []
        else [Error (t.offset, "requests remain without responses")]
    | _ -> [Error (t.offset, "premature end of stream")]
  end
