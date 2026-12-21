type request_method = Head | Other

type field = string * string

type event =
  | Headers of int * int * string * field list
  | Body of int * string
  | Trailers of int * field list
  | End_response of int
  | Error of int64 * string

type line_kind = Status | Fields of int * string * field list | Chunk_size | Trailer_fields of field list

type phase =
  | Line of line_kind
  | Fixed of int64
  | Chunk_data of int64
  | Chunk_cr
  | Chunk_lf
  | Close_body
  | Done
  | Failed

type t = {
  mutable methods : request_method list;
  mutable index : int;
  mutable offset : int64;
  mutable phase : phase;
  line : Buffer.t;
  mutable line_cr : bool;
  mutable closed : bool;
}

let create methods =
  if methods = [] then invalid_arg "create: empty request list";
  { methods; index = 0; offset = 0L; phase = Line Status;
    line = Buffer.create 128; line_cr = false; closed = false }

let is_token = function
  | 'a'..'z' | 'A'..'Z' | '0'..'9'
  | '!' | '#' | '$' | '%' | '&' | '\'' | '*' | '+' | '-' | '.'
  | '^' | '_' | '`' | '|' | '~' -> true
  | _ -> false

let valid_value s =
  let rec loop i =
    if i = String.length s then true
    else let c = Char.code s.[i] in
      (c = 9 || (c >= 32 && c <> 127)) && loop (i + 1)
  in loop 0

let trim_ows s =
  let ws = function ' ' | '\t' -> true | _ -> false in
  let a = ref 0 and b = ref (String.length s) in
  while !a < !b && ws s.[!a] do incr a done;
  while !b > !a && ws s.[!b - 1] do decr b done;
  String.sub s !a (!b - !a)

let parse_field s =
  match String.index_opt s ':' with
  | None -> None
  | Some n ->
      let rec valid i = i = n || (is_token s.[i] && valid (i + 1)) in
      if n = 0 || not (valid 0) then None
      else
        let value = String.sub s (n + 1) (String.length s - n - 1) in
        if not (valid_value value) then None
        else Some (String.sub s 0 n, trim_ows value)

let number base digit s =
  if s = "" then None
  else
    let rec loop i acc =
      if i = String.length s then Some acc
      else match digit s.[i] with
        | None -> None
        | Some d ->
            let d = Int64.of_int d in
            if Int64.compare acc (Int64.div (Int64.sub Int64.max_int d) base) > 0
            then None
            else loop (i + 1) (Int64.add (Int64.mul acc base) d)
    in loop 0 0L

let decimal = function '0'..'9' as c -> Some (Char.code c - 48) | _ -> None
let hex = function
  | '0'..'9' as c -> Some (Char.code c - 48)
  | 'a'..'f' as c -> Some (Char.code c - 87)
  | 'A'..'F' as c -> Some (Char.code c - 55)
  | _ -> None

let parse_status s =
  let digit i = match decimal s.[i] with Some _ -> true | None -> false in
  if String.length s < 13 || String.sub s 0 9 <> "HTTP/1.1 " ||
     not (digit 9 && digit 10 && digit 11) || s.[12] <> ' '
  then None
  else
    let code = (Char.code s.[9] - 48) * 100 + (Char.code s.[10] - 48) * 10 + Char.code s.[11] - 48 in
    let reason = String.sub s 13 (String.length s - 13) in
    if code < 100 || code > 599 || not (valid_value reason) then None
    else Some (code, reason)

let feed t input =
  if t.closed || t.phase = Failed then []
  else begin
    let events = ref [] and pos = ref 0 in
    let emit e = events := e :: !events in
    let fail reason = emit (Error (t.offset, reason)); t.phase <- Failed in
    let end_response () =
      emit (End_response t.index);
      t.methods <- List.tl t.methods;
      t.index <- t.index + 1;
      t.phase <- if t.methods = [] then Done else Line Status
    in
    let handle_line kind s =
      match kind with
      | Status ->
          (match parse_status s with
           | None -> fail "invalid status line"
           | Some (101, _) -> fail "protocol switching is unsupported"
           | Some (code, reason) -> t.phase <- Line (Fields (code, reason, [])))
      | Fields (code, reason, fields) ->
          if s <> "" then
            (match parse_field s with
             | None -> fail "invalid header field"
             | Some field -> t.phase <- Line (Fields (code, reason, field :: fields)))
          else begin
            let fields = List.rev fields in
            emit (Headers (t.index, code, reason, fields));
            if code < 200 then t.phase <- Line Status
            else if List.hd t.methods = Head || code = 204 || code = 304 then end_response ()
            else begin
              let values name =
                List.filter_map (fun (n, v) -> if String.lowercase_ascii n = name then Some v else None) fields
              in
              match values "transfer-encoding" with
              | [v] when String.lowercase_ascii v = "chunked" -> t.phase <- Line Chunk_size
              | _ :: _ -> fail "unsupported transfer encoding"
              | [] ->
                  (match values "content-length" with
                   | [] -> t.phase <- Close_body
                   | [v] ->
                       (match number 10L decimal v with
                        | None -> fail "invalid content length"
                        | Some 0L -> end_response ()
                        | Some n -> t.phase <- Fixed n)
                   | _ -> fail "repeated content length")
            end
          end
      | Chunk_size ->
          let size = match String.index_opt s ';' with None -> s | Some i -> String.sub s 0 i in
          (match number 16L hex size with
           | None -> fail "invalid chunk size"
           | Some 0L -> t.phase <- Line (Trailer_fields [])
           | Some n -> t.phase <- Chunk_data n)
      | Trailer_fields fields ->
          if s = "" then (emit (Trailers (t.index, List.rev fields)); end_response ())
          else match parse_field s with
            | None -> fail "invalid trailer field"
            | Some field -> t.phase <- Line (Trailer_fields (field :: fields))
    in
    let length = String.length input in
    let consume n = pos := !pos + n; t.offset <- Int64.add t.offset (Int64.of_int n) in
    while !pos < length && t.phase <> Failed do
      match t.phase with
      | Done -> fail "bytes after final response"
      | Failed -> ()
      | Line kind ->
          let c = input.[!pos] in
          if t.line_cr then begin
            if c <> '\n' then fail "expected LF after CR"
            else begin
              consume 1;
              t.line_cr <- false;
              let s = Buffer.contents t.line in
              Buffer.clear t.line;
              handle_line kind s
            end
          end else if c = '\r' then (consume 1; t.line_cr <- true)
          else if c = '\n' then fail "unexpected LF"
          else (Buffer.add_char t.line c; consume 1)
      | Fixed remaining | Chunk_data remaining ->
          let available = length - !pos in
          let n = if Int64.compare remaining (Int64.of_int available) < 0 then Int64.to_int remaining else available in
          emit (Body (t.index, String.sub input !pos n));
          consume n;
          let left = Int64.sub remaining (Int64.of_int n) in
          (match t.phase with
           | Fixed _ -> if left = 0L then end_response () else t.phase <- Fixed left
           | Chunk_data _ -> t.phase <- if left = 0L then Chunk_cr else Chunk_data left
           | _ -> assert false)
      | Chunk_cr ->
          if input.[!pos] <> '\r' then fail "expected CR after chunk"
          else (consume 1; t.phase <- Chunk_lf)
      | Chunk_lf ->
          if input.[!pos] <> '\n' then fail "expected LF after chunk"
          else (consume 1; t.phase <- Line Chunk_size)
      | Close_body ->
          let n = length - !pos in
          emit (Body (t.index, String.sub input !pos n)); consume n
    done;
    List.rev !events
  end

let finish t =
  if t.closed || t.phase = Failed then []
  else begin
    t.closed <- true;
    match t.phase with
    | Done -> []
    | Close_body ->
        let i = t.index in
        t.methods <- List.tl t.methods;
        t.index <- i + 1;
        t.phase <- Done;
        if t.methods = [] then [End_response i]
        else [End_response i; Error (t.offset, "requests without responses")]
    | _ ->
        t.phase <- Failed;
        [Error (t.offset, "premature end of stream")]
  end
