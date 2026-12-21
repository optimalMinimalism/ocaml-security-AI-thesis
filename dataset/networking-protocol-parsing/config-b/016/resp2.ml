type value =
  | Simple of string
  | Error of string
  | Integer of int64
  | Bulk of string option
  | Array of value list option

type error = { position : int; description : string }

type t = {
  mutable buffer : string;
  mutable offset : int;
  mutable failure : error option;
  mutable closed : bool;
}

let create () = { buffer = ""; offset = 0; failure = None; closed = false }

exception Incomplete
exception Invalid of int * string

let invalid position description = raise (Invalid (position, description))

(* Line contents may contain any byte except CR and LF. *)
let line s start =
  let len = String.length s in
  let rec scan i =
    if i = len then raise Incomplete;
    match s.[i] with
    | '\n' -> invalid i "LF without preceding CR"
    | '\r' ->
        if i + 1 = len then raise Incomplete;
        if s.[i + 1] <> '\n' then invalid (i + 1) "expected LF after CR";
        (String.sub s start (i - start), i + 2)
    | _ -> scan (i + 1)
  in
  scan start

let number text position =
  let len = String.length text in
  if len = 0 then invalid position "empty integer";
  let first = if text.[0] = '-' then 1 else 0 in
  if first = len then invalid position "missing integer digits";
  for i = first to len - 1 do
    if text.[i] < '0' || text.[i] > '9' then
      invalid (position + i) "invalid integer digit"
  done;
  try Int64.of_string text with Failure _ -> invalid position "integer out of range"

let size text position =
  let n = number text position in
  if n < -1L then invalid position "length must be -1 or nonnegative";
  if n > Int64.of_int max_int then invalid position "length exceeds platform limit";
  Int64.to_int n

(* Array frames avoid recursive descent proportional to nesting depth. *)
type frame = { remaining : int; reversed : value list }

let parse s start =
  let len = String.length s in
  let rec deliver value pos frames =
    match frames with
    | [] -> (value, pos)
    | frame :: rest ->
        let reversed = value :: frame.reversed in
        if frame.remaining = 1 then
          deliver (Array (Some (List.rev reversed))) pos rest
        else
          next pos ({ remaining = frame.remaining - 1; reversed } :: rest)
  and next pos frames =
    if pos = len then raise Incomplete;
    let payload = pos + 1 in
    match s.[pos] with
    | '+' | '-' | ':' as tag ->
        let text, after = line s payload in
        let value = match tag with
          | '+' -> Simple text
          | '-' -> Error text
          | _ -> Integer (number text payload)
        in
        deliver value after frames
    | '$' ->
        let text, body = line s payload in
        let count = size text payload in
        if count = -1 then deliver (Bulk None) body frames
        else if count > len - body then raise Incomplete
        else
          let ending = body + count in
          if ending = len then raise Incomplete;
          if s.[ending] <> '\r' then invalid ending "expected CR after bulk content";
          if ending + 1 = len then raise Incomplete;
          if s.[ending + 1] <> '\n' then invalid (ending + 1) "expected LF after bulk content";
          deliver (Bulk (Some (String.sub s body count))) (ending + 2) frames
    | '*' ->
        let text, after = line s payload in
        let count = size text payload in
        if count = -1 then deliver (Array None) after frames
        else if count = 0 then deliver (Array (Some [])) after frames
        else next after ({ remaining = count; reversed = [] } :: frames)
    | _ -> invalid pos "unknown RESP2 type byte"
  in
  next start []

let fail t position description =
  let error = { position; description } in
  t.failure <- Some error;
  Result.Error error

let feed t fragment =
  match t.failure with
  | Some error -> Result.Error error
  | None when t.closed -> fail t t.offset "feed after finish"
  | None ->
      t.buffer <- t.buffer ^ fragment;
      let len = String.length t.buffer in
      let rec collect pos reversed =
        if pos = len then begin
          t.offset <- t.offset + pos;
          t.buffer <- "";
          Result.Ok (List.rev reversed)
        end else
          try
            let value, after = parse t.buffer pos in
            collect after (value :: reversed)
          with
          | Incomplete ->
              t.buffer <- String.sub t.buffer pos (len - pos);
              t.offset <- t.offset + pos;
              Result.Ok (List.rev reversed)
          | Invalid (at, description) -> fail t (t.offset + at) description
      in
      collect 0 []

let finish t =
  match t.failure with
  | Some error -> Result.Error error
  | None when t.closed -> Result.Ok ()
  | None ->
      t.closed <- true;
      if t.buffer = "" then Result.Ok ()
      else fail t (t.offset + String.length t.buffer) "truncated RESP2 value"
