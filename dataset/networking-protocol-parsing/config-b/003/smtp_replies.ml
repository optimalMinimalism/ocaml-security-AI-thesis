type reply = {
  code : int;
  texts : string list;
}

type reason =
  | Invalid_code_character of char
  | Invalid_code of string
  | Invalid_separator of char
  | Line_too_short
  | Bare_lf
  | Cr_not_followed_by_lf
  | Inconsistent_code of { expected : int; actual : int }
  | Truncated_line
  | Unterminated_multiline

type parse_error = {
  reason : reason;
  offset : int;
}

type item = Reply of reply | Error of parse_error

type status = Active | Failed | Closed

type pending_reply = {
  code : int;
  reversed_texts : string list;
}

type t = {
  mutable status : status;
  mutable offset : int;
  mutable line_start : int;
  line : Buffer.t;
  mutable line_code : int;
  mutable pending_cr : int option;
  mutable pending_reply : pending_reply option;
}

let create () = {
  status = Active;
  offset = 0;
  line_start = 0;
  line = Buffer.create 128;
  line_code = 0;
  pending_cr = None;
  pending_reply = None;
}

let clear_payload t =
  Buffer.clear t.line;
  t.line_code <- 0;
  t.pending_cr <- None;
  t.pending_reply <- None

let fail t reason offset =
  t.status <- Failed;
  clear_payload t;
  Error { reason; offset }

let complete_line t next_offset =
  let raw = Buffer.contents t.line in
  let text = String.sub raw 4 (String.length raw - 4) in
  let code = t.line_code in
  let reversed_texts =
    match t.pending_reply with
    | None -> [text]
    | Some pending -> text :: pending.reversed_texts
  in
  let result =
    if raw.[3] = '-' then begin
      t.pending_reply <- Some { code; reversed_texts };
      None
    end else begin
      t.pending_reply <- None;
      Some (Reply { code; texts = List.rev reversed_texts })
    end
  in
  Buffer.clear t.line;
  t.line_code <- 0;
  t.pending_cr <- None;
  t.line_start <- next_offset;
  result

let consume t ch position =
  match t.pending_cr with
  | Some cr_offset ->
      if ch = '\n' then complete_line t (position + 1)
      else Some (fail t Cr_not_followed_by_lf cr_offset)
  | None ->
      let length = Buffer.length t.line in
      if ch = '\n' then
        Some (fail t Bare_lf position)
      else if ch = '\r' then
        if length < 4 then Some (fail t Line_too_short position)
        else begin
          t.pending_cr <- Some position;
          None
        end
      else if length < 3 then
        if ch < '0' || ch > '9' then
          Some (fail t (Invalid_code_character ch) position)
        else begin
          Buffer.add_char t.line ch;
          t.line_code <- t.line_code * 10 + Char.code ch - Char.code '0';
          if length = 2 && (t.line_code < 200 || t.line_code > 599) then
            let raw = Buffer.contents t.line in
            Some (fail t (Invalid_code raw) t.line_start)
          else None
        end
      else if length = 3 then
        if ch <> ' ' && ch <> '-' then
          Some (fail t (Invalid_separator ch) position)
        else begin
          match t.pending_reply with
          | Some pending when pending.code <> t.line_code ->
              Some (fail t
                (Inconsistent_code {
                  expected = pending.code;
                  actual = t.line_code;
                }) t.line_start)
          | _ ->
              Buffer.add_char t.line ch;
              None
        end
      else begin
        Buffer.add_char t.line ch;
        None
      end

let feed t fragment =
  let length = String.length fragment in
  let rec loop index reversed_items =
    if t.status <> Active || index = length then
      List.rev reversed_items
    else begin
      let position = t.offset in
      t.offset <- position + 1;
      let result = consume t fragment.[index] position in
      let reversed_items =
        match result with
        | None -> reversed_items
        | Some item -> item :: reversed_items
      in
      loop (index + 1) reversed_items
    end
  in
  loop 0 []

let finish t =
  match t.status with
  | Closed -> []
  | Failed ->
      t.status <- Closed;
      []
  | Active ->
      let result =
        if Buffer.length t.line <> 0 || t.pending_cr <> None then
          [Error { reason = Truncated_line; offset = t.offset }]
        else
          match t.pending_reply with
          | Some _ ->
              [Error { reason = Unterminated_multiline; offset = t.offset }]
          | None -> []
      in
      t.status <- Closed;
      clear_payload t;
      result
