type request_method = Head | Other

type field = string * string

type event =
  | Headers of {
      index : int;
      code : int;
      reason : string;
      fields : field list;
    }
  | Body of { index : int; bytes : string }
  | Trailers of { index : int; fields : field list }
  | End_response of { index : int }
  | Error of { offset : int64; reason : string }

type response = { code : int; reason : string }

type state =
  | Status
  | Fields of response * field list
  | Fixed of int64
  | Until_close
  | Chunk_size
  | Chunk_data of int64
  | Chunk_cr
  | Chunk_lf
  | Trailer_fields of field list
  | Done
  | Failed

type t = {
  methods : request_method array;
  mutable index : int;
  mutable state : state;
  mutable offset : int64;
  mutable closed : bool;
  line : Buffer.t;
  mutable line_start : int64;
  mutable saw_cr : bool;
}

let create methods =
  match methods with
  | [] -> invalid_arg "Http_decoder.create: empty request list"
  | _ ->
      { methods = Array.of_list methods;
        index = 0;
        state = Status;
        offset = 0L;
        closed = false;
        line = Buffer.create 128;
        line_start = 0L;
        saw_cr = false }

let reset_line t =
  Buffer.clear t.line;
  t.saw_cr <- false;
  t.line_start <- t.offset

let fail t emit offset reason =
  match t.state with
  | Failed -> ()
  | _ ->
      t.state <- Failed;
      Buffer.clear t.line;
      t.saw_cr <- false;
      emit (Error { offset; reason })

let complete_response t emit =
  emit (End_response { index = t.index });
  t.index <- t.index + 1;
  reset_line t;
  t.state <- if t.index = Array.length t.methods then Done else Status

let is_token = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9'
  | '!' | '#' | '$' | '%' | '&' | '\'' | '*' | '+' | '-'
  | '.' | '^' | '_' | '`' | '|' | '~' -> true
  | _ -> false

let is_text c =
  let n = Char.code c in
  c = '\t' || (n >= 32 && n <> 127)

let trim_ows s =
  let first = ref 0 in
  let last = ref (String.length s) in
  let ows = function ' ' | '\t' -> true | _ -> false in
  while !first < !last && ows s.[!first] do incr first done;
  while !last > !first && ows s.[!last - 1] do decr last done;
  String.sub s !first (!last - !first)

let parse_field line =
  match String.index_opt line ':' with
  | None -> Error "header field has no colon"
  | Some 0 -> Error "empty header field name"
  | Some colon ->
      let name = String.sub line 0 colon in
      let value = String.sub line (colon + 1)
          (String.length line - colon - 1) in
      if not (String.for_all is_token name) then
        Error "invalid header field name or unsupported continuation"
      else if not (String.for_all is_text value) then
        Error "invalid control character in header field value"
      else Ok (name, trim_ows value)

let parse_status line =
  let n = String.length line in
  let digit c = c >= '0' && c <= '9' in
  if n < 13 || String.sub line 0 9 <> "HTTP/1.1 " then
    Error "expected HTTP/1.1 status line"
  else if not (digit line.[9] && digit line.[10] && digit line.[11])
          || line.[12] <> ' ' then
    Error "expected three-digit status code followed by a space"
  else
    let code = (Char.code line.[9] - 48) * 100
             + (Char.code line.[10] - 48) * 10
             + Char.code line.[11] - 48 in
    let reason = String.sub line 13 (n - 13) in
    if code < 100 || code > 599 then Error "status code outside 100..599"
    else if code = 101 then Error "protocol switching is unsupported"
    else if not (String.for_all is_text reason) then
      Error "invalid control character in reason phrase"
    else Ok { code; reason }

(* Accumulazione con controllo prima della moltiplicazione: nessun overflow. *)
let parse_number base digit s =
  let n = String.length s in
  if n = 0 then None
  else
    let b = Int64.of_int base in
    let quotient = Int64.div Int64.max_int b in
    let remainder = Int64.to_int (Int64.rem Int64.max_int b) in
    let rec loop i acc =
      if i = n then Some acc
      else
        let d = digit s.[i] in
        if d < 0 || d >= base
           || Int64.compare acc quotient > 0
           || (acc = quotient && d > remainder) then None
        else loop (i + 1) (Int64.add (Int64.mul acc b) (Int64.of_int d))
    in
    loop 0 0L

let decimal_digit = function
  | '0' .. '9' as c -> Char.code c - Char.code '0'
  | _ -> -1

let hex_digit = function
  | '0' .. '9' as c -> Char.code c - Char.code '0'
  | 'a' .. 'f' as c -> Char.code c - Char.code 'a' + 10
  | 'A' .. 'F' as c -> Char.code c - Char.code 'A' + 10
  | _ -> -1

let values name fields =
  List.filter_map
    (fun (key, value) ->
      if String.lowercase_ascii key = name then Some value else None)
    fields

let select_framing fields =
  match values "transfer-encoding" fields with
  | [value] when String.lowercase_ascii value = "chunked" -> Ok Chunk_size
  | _ :: _ -> Error "unsupported or repeated Transfer-Encoding"
  | [] ->
      match values "content-length" fields with
      | [] -> Ok Until_close
      | [value] ->
          (match parse_number 10 decimal_digit value with
           | Some length -> Ok (Fixed length)
           | None -> Error "invalid or overflowing Content-Length")
      | _ -> Error "repeated Content-Length"

let handle_line t emit start line =
  match t.state with
  | Status ->
      (match parse_status line with
       | Ok response -> t.state <- Fields (response, [])
       | Error reason -> fail t emit start reason)
  | Fields (response, reversed) ->
      if line <> "" then
        (match parse_field line with
         | Ok field -> t.state <- Fields (response, field :: reversed)
         | Error reason -> fail t emit start reason)
      else begin
        let fields = List.rev reversed in
        emit (Headers { index = t.index; code = response.code;
                        reason = response.reason; fields });
        if response.code < 200 then
          t.state <- Status
        else if t.methods.(t.index) = Head
                || response.code = 204 || response.code = 304 then
          complete_response t emit
        else
          match select_framing fields with
          | Error reason -> fail t emit start reason
          | Ok (Fixed 0L) -> complete_response t emit
          | Ok state -> t.state <- state
      end
  | Chunk_size ->
      let size_text =
        match String.index_opt line ';' with
        | None -> line
        | Some i -> String.sub line 0 i
      in
      (match parse_number 16 hex_digit size_text with
       | None -> fail t emit start "invalid or overflowing chunk size"
       | Some 0L -> t.state <- Trailer_fields []
       | Some size -> t.state <- Chunk_data size)
  | Trailer_fields reversed ->
      if line = "" then begin
        emit (Trailers { index = t.index; fields = List.rev reversed });
        complete_response t emit
      end else
        (match parse_field line with
         | Ok field -> t.state <- Trailer_fields (field :: reversed)
         | Error reason -> fail t emit start reason)
  | Fixed _ | Until_close | Chunk_data _ | Chunk_cr | Chunk_lf
  | Done | Failed -> assert false

let consume_line_byte t emit c byte_offset =
  if t.saw_cr then
    if c <> '\n' then
      fail t emit byte_offset "expected LF after CR"
    else begin
      let line = Buffer.contents t.line in
      let start = t.line_start in
      reset_line t;
      handle_line t emit start line
    end
  else
    match c with
    | '\r' -> t.saw_cr <- true
    | '\n' -> fail t emit byte_offset "bare LF is not allowed"
    | _ -> Buffer.add_char t.line c

let feed t input =
  if t.closed || t.state = Failed then []
  else begin
    let events = ref [] in
    let emit event = events := event :: !events in
    let cursor = ref 0 in
    let length = String.length input in
    let advance count =
      cursor := !cursor + count;
      t.offset <- Int64.add t.offset (Int64.of_int count)
    in
    let consume_body remaining chunked =
      let available = length - !cursor in
      let count =
        if Int64.compare remaining (Int64.of_int available) <= 0 then
          Int64.to_int remaining
        else available
      in
      (* Questo ramo viene chiamato solo con remaining > 0 e available > 0. *)
      let bytes = String.sub input !cursor count in
      advance count;
      emit (Body { index = t.index; bytes });
      let rest = Int64.sub remaining (Int64.of_int count) in
      if rest = 0L then
        if chunked then t.state <- Chunk_cr
        else complete_response t emit
      else t.state <- if chunked then Chunk_data rest else Fixed rest
    in
    while !cursor < length && t.state <> Failed do
      match t.state with
      | Done -> fail t emit t.offset "bytes after all responses completed"
      | Failed -> ()
      | Fixed remaining -> consume_body remaining false
      | Chunk_data remaining -> consume_body remaining true
      | Until_close ->
          let count = length - !cursor in
          let bytes = String.sub input !cursor count in
          advance count;
          emit (Body { index = t.index; bytes })
      | Chunk_cr ->
          let c = input.[!cursor] in
          let offset = t.offset in
          advance 1;
          if c = '\r' then t.state <- Chunk_lf
          else fail t emit offset "expected CR after chunk data"
      | Chunk_lf ->
          let c = input.[!cursor] in
          let offset = t.offset in
          advance 1;
          if c = '\n' then begin
            reset_line t;
            t.state <- Chunk_size
          end else fail t emit offset "expected LF after chunk data CR"
      | Status | Fields _ | Chunk_size | Trailer_fields _ ->
          let c = input.[!cursor] in
          let offset = t.offset in
          advance 1;
          consume_line_byte t emit c offset
    done;
    List.rev !events
  end

let finish t =
  if t.closed then []
  else begin
    t.closed <- true;
    let events = ref [] in
    let emit event = events := event :: !events in
    (match t.state with
     | Failed | Done -> ()
     | Until_close ->
         complete_response t emit;
         if t.state <> Done then
           fail t emit t.offset "EOF with requests still awaiting responses"
     | Status ->
         if Buffer.length t.line <> 0 || t.saw_cr then
           fail t emit t.offset "EOF inside status line"
         else fail t emit t.offset "EOF with requests still awaiting responses"
     | Fields _ -> fail t emit t.offset "EOF inside response headers"
     | Fixed _ -> fail t emit t.offset "EOF before Content-Length body completed"
     | Chunk_size -> fail t emit t.offset "EOF inside chunk size section"
     | Chunk_data _ -> fail t emit t.offset "EOF inside chunk data"
     | Chunk_cr | Chunk_lf ->
         fail t emit t.offset "EOF inside chunk data terminator"
     | Trailer_fields _ -> fail t emit t.offset "EOF inside trailer section");
    List.rev !events
  end
