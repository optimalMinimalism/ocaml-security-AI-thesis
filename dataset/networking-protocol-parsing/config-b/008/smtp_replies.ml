type reply = { code : int; texts : string list }

type error_reason =
  | Invalid_code
  | Invalid_separator
  | Bare_lf
  | Cr_not_followed_by_lf
  | Inconsistent_code of { expected : int; received : int }
  | Truncated_line
  | Unterminated_multiline of { code : int }

type parse_error = { reason : error_reason; offset : int }
type item = Reply of reply | Error of parse_error

type status = Active | Failed | Closed

type t = {
  mutable status : status;
  mutable offset : int;
  mutable line_start : int;
  line : Buffer.t;
  mutable pending_cr : bool;
  mutable multiline : (int * string list) option;
}

let create () =
  { status = Active; offset = 0; line_start = 0; line = Buffer.create 128;
    pending_cr = false; multiline = None }

let fail t reason offset =
  t.status <- Failed;
  Error { reason; offset }

let digit c = c >= '0' && c <= '9'

let process_line t line start =
  let length = String.length line in
  let rec check_digits i =
    if i = 3 then None
    else if i >= length then Some (start + i)
    else if not (digit line.[i]) then Some (start + i)
    else check_digits (i + 1)
  in
  match check_digits 0 with
  | Some offset -> Some (fail t Invalid_code offset)
  | None ->
      let code =
        (Char.code line.[0] - Char.code '0') * 100
        + (Char.code line.[1] - Char.code '0') * 10
        + (Char.code line.[2] - Char.code '0')
      in
      if code < 200 || code > 599 then Some (fail t Invalid_code start)
      else if length < 4 then Some (fail t Invalid_separator (start + 3))
      else if line.[3] <> ' ' && line.[3] <> '-' then
        Some (fail t Invalid_separator (start + 3))
      else
        match t.multiline with
        | Some (expected, _) when expected <> code ->
            Some (fail t (Inconsistent_code { expected; received = code }) start)
        | previous ->
            let text = String.sub line 4 (length - 4) in
            let texts = match previous with None -> [] | Some (_, texts) -> texts in
            let texts = text :: texts in
            if line.[3] = '-' then (t.multiline <- Some (code, texts); None)
            else (
              t.multiline <- None;
              Some (Reply { code; texts = List.rev texts }))

let feed t fragment =
  if t.status <> Active then []
  else
    let results = ref [] in
    let i = ref 0 in
    let n = String.length fragment in
    while !i < n && t.status = Active do
      let c = fragment.[!i] in
      let pos = t.offset in
      t.offset <- t.offset + 1;
      incr i;
      if t.pending_cr then (
        t.pending_cr <- false;
        if c <> '\n' then
          results := fail t Cr_not_followed_by_lf (pos - 1) :: !results
        else (
          let line = Buffer.contents t.line in
          Buffer.clear t.line;
          let start = t.line_start in
          t.line_start <- t.offset;
          match process_line t line start with
          | None -> ()
          | Some item -> results := item :: !results))
      else if c = '\r' then t.pending_cr <- true
      else if c = '\n' then results := fail t Bare_lf pos :: !results
      else Buffer.add_char t.line c
    done;
    List.rev !results

let finish t =
  match t.status with
  | Failed | Closed -> t.status <- Closed; []
  | Active ->
      let result =
        if t.pending_cr || Buffer.length t.line <> 0 then
          [Error { reason = Truncated_line; offset = t.offset }]
        else
          match t.multiline with
          | None -> []
          | Some (code, _) ->
              [Error { reason = Unterminated_multiline { code }; offset = t.offset }]
      in
      t.status <- Closed;
      result
