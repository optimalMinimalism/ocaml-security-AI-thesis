type reply = {
  code : int;
  texts : string list;
}

type reason =
  | Invalid_digit of char
  | Invalid_code of int
  | Invalid_separator of char
  | Header_too_short
  | Bare_lf
  | Bare_cr
  | Inconsistent_code of { expected : int; actual : int }
  | Truncated_line
  | Unterminated_multiline of int

type parse_error = {
  reason : reason;
  offset : int;
}

type item = Reply of reply | Error of parse_error

type status = Active | Failed | Closed

type t = {
  mutable status : status;
  mutable position : int;
  mutable line_start : int;
  line : Buffer.t;
  mutable pending_cr : bool;
  mutable multiline : (int * string list) option;
}

let create () = {
  status = Active;
  position = 0;
  line_start = 0;
  line = Buffer.create 128;
  pending_cr = false;
  multiline = None;
}

let parse_line t s =
  let length = String.length s in
  let error reason index =
    Result.Error { reason; offset = t.line_start + index }
  in
  let rec check_digits index =
    if index = 3 then Result.Ok ()
    else if index >= length then error Header_too_short length
    else
      match s.[index] with
      | '0' .. '9' -> check_digits (index + 1)
      | c -> error (Invalid_digit c) index
  in
  match check_digits 0 with
  | Result.Error e -> Result.Error e
  | Result.Ok () ->
      let digit i = Char.code s.[i] - Char.code '0' in
      let code = (100 * digit 0) + (10 * digit 1) + digit 2 in
      if code < 200 || code > 599 then error (Invalid_code code) 0
      else if length < 4 then error Header_too_short length
      else if s.[3] <> ' ' && s.[3] <> '-' then
        error (Invalid_separator s.[3]) 3
      else
        let text = String.sub s 4 (length - 4) in
        let conclude texts =
          if s.[3] = '-' then begin
            t.multiline <- Some (code, texts);
            Result.Ok None
          end else begin
            t.multiline <- None;
            Result.Ok (Some { code; texts = List.rev texts })
          end
        in
        match t.multiline with
        | None -> conclude [text]
        | Some (expected, texts) ->
            if expected <> code then
              error (Inconsistent_code { expected; actual = code }) 0
            else conclude (text :: texts)

let feed t fragment =
  match t.status with
  | Failed | Closed -> []
  | Active ->
      let output = ref [] in
      let fail reason offset =
        output := Error { reason; offset } :: !output;
        t.status <- Failed;
        Buffer.clear t.line;
        t.pending_cr <- false;
        t.multiline <- None
      in
      let index = ref 0 in
      while !index < String.length fragment && t.status = Active do
        let c = fragment.[!index] in
        let offset = t.position in
        incr index;
        t.position <- t.position + 1;
        if t.pending_cr then begin
          if c <> '\n' then fail Bare_cr (offset - 1)
          else begin
            t.pending_cr <- false;
            let line = Buffer.contents t.line in
            Buffer.clear t.line;
            (match parse_line t line with
             | Result.Error e -> fail e.reason e.offset
             | Result.Ok None -> ()
             | Result.Ok (Some reply) ->
                 output := Reply reply :: !output);
            t.line_start <- t.position
          end
        end else
          match c with
          | '\r' -> t.pending_cr <- true
          | '\n' -> fail Bare_lf offset
          | _ -> Buffer.add_char t.line c
      done;
      List.rev !output

let finish t =
  match t.status with
  | Closed -> []
  | Failed ->
      t.status <- Closed;
      []
  | Active ->
      let result =
        if t.pending_cr || Buffer.length t.line > 0 then
          [Error { reason = Truncated_line; offset = t.position }]
        else
          match t.multiline with
          | None -> []
          | Some (code, _) ->
              [Error {
                reason = Unterminated_multiline code;
                offset = t.position;
              }]
      in
      t.status <- Closed;
      Buffer.clear t.line;
      t.pending_cr <- false;
      t.multiline <- None;
      result
