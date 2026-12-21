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

type status = { code : int; reason : string }

type state =
  | Status
  | Header_lines of status * field list
  | Fixed of int64
  | Until_close
  | Chunk_size
  | Chunk_data of int64
  | Chunk_end of int
  | Trailer_lines of field list
  | Done
  | Terminal

type t = {
  mutable methods : request_method list;
  mutable index : int;
  mutable state : state;
  mutable offset : int64;
  line : Buffer.t;
  mutable line_start : int64;
  mutable saw_cr : bool;
  mutable stopped : bool;
}

let create methods =
  match methods with
  | [] -> invalid_arg "Http_decoder.create: empty request list"
  | _ ->
      { methods; index = 0; state = Status; offset = 0L;
        line = Buffer.create 128; line_start = 0L;
        saw_cr = false; stopped = false }

let reset_line t =
  Buffer.clear t.line;
  t.saw_cr <- false;
  t.line_start <- t.offset

let fail t emit offset reason =
  if not t.stopped then begin
    t.stopped <- true;
    t.state <- Terminal;
    emit (Error { offset; reason })
  end

let complete t emit =
  emit (End_response { index = t.index });
  (match t.methods with
   | _ :: rest -> t.methods <- rest
   | [] -> assert false);
  t.index <- t.index + 1;
  reset_line t;
  t.state <- (if t.methods = [] then Done else Status)

let is_token = function
  | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9'
  | '!' | '#' | '$' | '%' | '&' | '\'' | '*' | '+' | '-'
  | '.' | '^' | '_' | '`' | '|' | '~' -> true
  | _ -> false

let valid_text s =
  String.for_all
    (fun c -> c = '\t' || (Char.code c >= 32 && Char.code c <> 127)) s

let trim_ows s =
  let is_ows c = c = ' ' || c = '\t' in
  let first = ref 0 and last = ref (String.length s) in
  while !first < !last && is_ows s.[!first] do incr first done;
  while !last > !first && is_ows s.[!last - 1] do decr last done;
  String.sub s !first (!last - !first)

let parse_field s =
  match String.index_opt s ':' with
  | None -> Error "header field has no colon"
  | Some p ->
      let name = String.sub s 0 p in
      let value = String.sub s (p + 1) (String.length s - p - 1) in
      if name = "" || not (String.for_all is_token name) then
        Error "invalid header field name (folding is unsupported)"
      else if not (valid_text value) then Error "invalid header field value"
      else Ok (name, trim_ows value)

let parse_status s =
  let n = String.length s in
  if n < 13 || String.sub s 0 9 <> "HTTP/1.1 " || s.[12] <> ' ' then
    Error "expected HTTP/1.1, three-digit status and a following space"
  else
    let digit c = c >= '0' && c <= '9' in
    if not (digit s.[9] && digit s.[10] && digit s.[11]) then
      Error "invalid status code"
    else
      let code =
        (Char.code s.[9] - 48) * 100
        + (Char.code s.[10] - 48) * 10 + Char.code s.[11] - 48
      in
      let reason = String.sub s 13 (n - 13) in
      if code < 100 || code > 599 then Error "status code outside 100..599"
      else if code = 101 then Error "protocol switching is unsupported"
      else if not (valid_text reason) then Error "invalid reason phrase"
      else Ok { code; reason }

(* Checked accumulation: no signed overflow, including at Int64.max_int. *)
let parse_number base digit s =
  if s = "" then Error "empty integer"
  else
    let rec loop i value =
      if i = String.length s then Ok value
      else
        let d = digit s.[i] in
        if d < 0 || d >= base then Error "invalid integer digit"
        else
          let d64 = Int64.of_int d and b64 = Int64.of_int base in
          let limit = Int64.div (Int64.sub Int64.max_int d64) b64 in
          if Int64.compare value limit > 0 then Error "integer exceeds int64"
          else loop (i + 1) (Int64.add (Int64.mul value b64) d64)
    in
    loop 0 0L

let decimal = function
  | '0' .. '9' as c -> Char.code c - Char.code '0'
  | _ -> -1

let hexadecimal = function
  | '0' .. '9' as c -> Char.code c - Char.code '0'
  | 'a' .. 'f' as c -> Char.code c - Char.code 'a' + 10
  | 'A' .. 'F' as c -> Char.code c - Char.code 'A' + 10
  | _ -> -1

let values name fields =
  List.filter_map
    (fun (key, value) ->
      if String.lowercase_ascii key = name then Some value else None)
    fields

let choose_body t emit at st fields =
  emit (Headers { index = t.index; code = st.code;
                  reason = st.reason; fields });
  if st.code < 200 then t.state <- Status
  else if t.methods = Head :: List.tl t.methods
          || st.code = 204 || st.code = 304 then
    complete t emit
  else
    match values "transfer-encoding" fields with
    | [value] when String.lowercase_ascii value = "chunked" ->
        t.state <- Chunk_size
    | _ :: _ -> fail t emit at "unsupported or repeated Transfer-Encoding"
    | [] ->
        match values "content-length" fields with
        | [] -> t.state <- Until_close
        | [value] ->
            (match parse_number 10 decimal value with
             | Error reason -> fail t emit at ("invalid Content-Length: " ^ reason)
             | Ok 0L -> complete t emit
             | Ok size -> t.state <- Fixed size)
        | _ -> fail t emit at "repeated Content-Length"

let process_line t emit at s =
  match t.state with
  | Status ->
      (match parse_status s with
       | Ok st -> t.state <- Header_lines (st, [])
       | Error reason -> fail t emit at reason)
  | Header_lines (st, reversed) ->
      if s = "" then choose_body t emit at st (List.rev reversed)
      else
        (match parse_field s with
         | Ok field -> t.state <- Header_lines (st, field :: reversed)
         | Error reason -> fail t emit at reason)
  | Chunk_size ->
      let size_text =
        match String.index_opt s ';' with
        | None -> s
        | Some p -> String.sub s 0 p
      in
      (match parse_number 16 hexadecimal size_text with
       | Ok 0L -> t.state <- Trailer_lines []
       | Ok size -> t.state <- Chunk_data size
       | Error reason -> fail t emit at ("invalid chunk size: " ^ reason))
  | Trailer_lines reversed ->
      if s = "" then begin
        emit (Trailers { index = t.index; fields = List.rev reversed });
        complete t emit
      end else
        (match parse_field s with
         | Ok field -> t.state <- Trailer_lines (field :: reversed)
         | Error reason -> fail t emit at reason)
  | _ -> assert false

let feed t input =
  if t.stopped then []
  else
    let events = ref [] in
    let emit event = events := event :: !events in
    let length = String.length input in
    let pos = ref 0 in
    let advance count =
      pos := !pos + count;
      t.offset <- Int64.add t.offset (Int64.of_int count)
    in
    let body_count remaining =
      let available = length - !pos in
      if Int64.compare remaining (Int64.of_int available) >= 0 then available
      else Int64.to_int remaining
    in
    while !pos < length && not t.stopped do
      match t.state with
      | Done -> fail t emit t.offset "bytes after all requests completed"
      | Terminal -> assert false
      | Fixed remaining ->
          let count = body_count remaining in
          emit (Body { index = t.index; bytes = String.sub input !pos count });
          advance count;
          let left = Int64.sub remaining (Int64.of_int count) in
          if left = 0L then complete t emit else t.state <- Fixed left
      | Until_close ->
          let count = length - !pos in
          emit (Body { index = t.index; bytes = String.sub input !pos count });
          advance count
      | Chunk_data remaining ->
          let count = body_count remaining in
          emit (Body { index = t.index; bytes = String.sub input !pos count });
          advance count;
          let left = Int64.sub remaining (Int64.of_int count) in
          t.state <- (if left = 0L then Chunk_end 0 else Chunk_data left)
      | Chunk_end phase ->
          let expected = if phase = 0 then '\r' else '\n' in
          if input.[!pos] <> expected then
            fail t emit t.offset "expected CRLF after chunk data"
          else begin
            advance 1;
            if phase = 0 then t.state <- Chunk_end 1
            else begin reset_line t; t.state <- Chunk_size end
          end
      | Status | Header_lines _ | Chunk_size | Trailer_lines _ ->
          let c = input.[!pos] in
          let at = t.offset in
          advance 1;
          if t.saw_cr then
            if c <> '\n' then fail t emit at "CR not followed by LF"
            else begin
              let s = Buffer.contents t.line in
              let start = t.line_start in
              reset_line t;
              process_line t emit start s
            end
          else if c = '\r' then t.saw_cr <- true
          else if c = '\n' then fail t emit at "bare LF"
          else Buffer.add_char t.line c
    done;
    List.rev !events

let finish t =
  if t.stopped then []
  else begin
    let events = ref [] in
    let emit event = events := event :: !events in
    (match t.state with
     | Until_close ->
         complete t emit;
         if t.methods <> [] then
           fail t emit t.offset "end of stream with unanswered requests"
     | Done -> ()
     | Status when Buffer.length t.line = 0 && not t.saw_cr ->
         fail t emit t.offset "end of stream with unanswered requests"
     | Status | Header_lines _ | Fixed _ | Chunk_size | Chunk_data _
     | Chunk_end _ | Trailer_lines _ ->
         fail t emit t.offset "premature end of stream"
     | Terminal -> ());
    t.stopped <- true;
    t.state <- Terminal;
    List.rev !events
  end
