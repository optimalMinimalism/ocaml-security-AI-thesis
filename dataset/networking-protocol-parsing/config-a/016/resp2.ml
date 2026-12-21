type value =
  | Simple of string
  | Error of string
  | Integer of int64
  | Bulk of string option
  | Array of value list option

type error = { position : int; description : string }

type frame = { mutable remaining : int; mutable items : value list }

type state =
  | Prefix
  | Line of char * int * Buffer.t * bool
  | Bulk_data of int * Buffer.t
  | Bulk_cr of Buffer.t
  | Bulk_lf of Buffer.t

type t = {
  mutable position : int;
  mutable state : state;
  mutable stack : frame list;
  mutable failure : error option;
  mutable closed : bool;
}

let create () =
  { position = 0; state = Prefix; stack = []; failure = None; closed = false }

exception Invalid of error

let fail position description = raise (Invalid { position; description })

let parse_int64 start s =
  let len = String.length s in
  if len = 0 then fail start "expected decimal integer";
  let first = if s.[0] = '-' then 1 else 0 in
  if first = len then fail (start + first) "expected digit";
  for i = first to len - 1 do
    if s.[i] < '0' || s.[i] > '9' then
      fail (start + i) "expected decimal digit"
  done;
  match Int64.of_string_opt s with
  | Some n -> n
  | None -> fail start "integer out of range"

let parse_length start s =
  let n = parse_int64 start s in
  if n < -1L then fail start "length must be -1 or nonnegative";
  if n > Int64.of_int max_int then fail start "length out of range";
  Int64.to_int n

let feed t input =
  match t.failure with
  | Some e -> Result.Error e
  | None ->
      if t.closed then (
        let e = { position = t.position; description = "decoder already finished" } in
        t.failure <- Some e;
        Result.Error e
      ) else
        let output = ref [] in
        let rec emit v =
          match t.stack with
          | [] -> output := v :: !output
          | frame :: rest ->
              frame.items <- v :: frame.items;
              frame.remaining <- frame.remaining - 1;
              if frame.remaining = 0 then (
                t.stack <- rest;
                emit (Array (Some (List.rev frame.items)))
              )
        in
        let complete_line kind start buf =
          let s = Buffer.contents buf in
          t.state <- Prefix;
          match kind with
          | '+' -> emit (Simple s)
          | '-' -> emit (Error s)
          | ':' -> emit (Integer (parse_int64 start s))
          | '$' ->
              let n = parse_length start s in
              if n = -1 then emit (Bulk None)
              else if n = 0 then t.state <- Bulk_cr (Buffer.create 0)
              else t.state <- Bulk_data (n, Buffer.create (min n 4096))
          | '*' ->
              let n = parse_length start s in
              if n = -1 then emit (Array None)
              else if n = 0 then emit (Array (Some []))
              else t.stack <- { remaining = n; items = [] } :: t.stack
          | _ -> assert false
        in
        try
          String.iter (fun c ->
            let pos = t.position in
            (match t.state with
             | Prefix ->
                 (match c with
                  | '+' | '-' | ':' | '$' | '*' ->
                      t.state <- Line (c, pos + 1, Buffer.create 32, false)
                  | _ -> fail pos "invalid RESP2 type prefix")
             | Line (kind, start, buf, saw_cr) ->
                 if saw_cr then (
                   if c <> '\n' then fail pos "expected LF after CR";
                   complete_line kind start buf
                 ) else if c = '\r' then
                   t.state <- Line (kind, start, buf, true)
                 else if c = '\n' then fail pos "unexpected LF in line"
                 else Buffer.add_char buf c
             | Bulk_data (remaining, buf) ->
                 Buffer.add_char buf c;
                 if remaining = 1 then t.state <- Bulk_cr buf
                 else t.state <- Bulk_data (remaining - 1, buf)
             | Bulk_cr buf ->
                 if c <> '\r' then fail pos "expected CR after bulk data";
                 t.state <- Bulk_lf buf
             | Bulk_lf buf ->
                 if c <> '\n' then fail pos "expected LF after bulk data";
                 t.state <- Prefix;
                 emit (Bulk (Some (Buffer.contents buf))));
            t.position <- pos + 1
          ) input;
          Result.Ok (List.rev !output)
        with Invalid e ->
          t.failure <- Some e;
          Result.Error e

let finish t =
  match t.failure with
  | Some e -> Result.Error e
  | None ->
      if t.closed then Result.Ok ()
      else match t.state, t.stack with
        | Prefix, [] -> t.closed <- true; Result.Ok ()
        | _ ->
            let e = { position = t.position; description = "truncated RESP2 value" } in
            t.failure <- Some e;
            Result.Error e
