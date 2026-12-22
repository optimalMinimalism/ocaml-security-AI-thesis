type value =
  | Simple of string
  | Error of string
  | Integer of int64
  | Bulk of string option
  | Array of value list option

type error = {
  position : int;
  description : string;
}

type line_kind = Simple_line | Error_line | Integer_line | Bulk_length | Array_length

type line = {
  kind : line_kind;
  start : int;
  text : Buffer.t;
  mutable cr : bool;
}

type mode =
  | Await
  | Line of line
  | Data of Buffer.t * int
  | Bulk_cr of Buffer.t
  | Bulk_lf of Buffer.t

type frame = {
  mutable remaining : int;
  mutable reversed : value list;
}

type t = {
  mutable position : int;
  mutable mode : mode;
  mutable stack : frame list;
  mutable failure : error option;
  mutable closed : bool;
}

exception Decode_error of error

let fail position description =
  raise (Decode_error { position; description })

let create () = {
  position = 0;
  mode = Await;
  stack = [];
  failure = None;
  closed = false;
}

(* Validate decimal syntax before calling of_string, which also accepts
   OCaml-specific forms that are not RESP decimal numbers. *)
let decimal start s =
  let n = String.length s in
  if n = 0 then fail start "Numero decimale vuoto";
  let first = if s.[0] = '-' || s.[0] = '+' then 1 else 0 in
  if first = n then fail start "Numero decimale senza cifre";
  for i = first to n - 1 do
    if s.[i] < '0' || s.[i] > '9' then
      fail (start + i) "Carattere non valido in un numero decimale"
  done;
  try Int64.of_string s
  with Failure _ -> fail start "Numero fuori dall'intervallo int64"

(* Frames avoid recursion proportional to nesting while reading. Completing
   nested arrays uses a tail call, so deeply nested input does not use the
   OCaml call stack. *)
let rec deliver t output value =
  match t.stack with
  | [] -> output := value :: !output
  | frame :: rest ->
      frame.reversed <- value :: frame.reversed;
      frame.remaining <- frame.remaining - 1;
      if frame.remaining = 0 then begin
        t.stack <- rest;
        deliver t output (Array (Some (List.rev frame.reversed)))
      end

let complete_line t output line =
  let s = Buffer.contents line.text in
  t.mode <- Await;
  match line.kind with
  | Simple_line -> deliver t output (Simple s)
  | Error_line -> deliver t output (Error s)
  | Integer_line -> deliver t output (Integer (decimal line.start s))
  | Bulk_length ->
      let n = decimal line.start s in
      if n = -1L then deliver t output (Bulk None)
      else if n < 0L then
        fail line.start "Lunghezza bulk negativa diversa da -1"
      else if n > Int64.of_int Sys.max_string_length then
        fail line.start "Lunghezza bulk superiore al limite delle stringhe OCaml"
      else begin
        let b = Buffer.create 64 in
        let count = Int64.to_int n in
        t.mode <- if count = 0 then Bulk_cr b else Data (b, count)
      end
  | Array_length ->
      let n = decimal line.start s in
      if n = -1L then deliver t output (Array None)
      else if n < 0L then
        fail line.start "Lunghezza array negativa diversa da -1"
      else if n > Int64.of_int max_int then
        fail line.start "Lunghezza array superiore al limite degli interi OCaml"
      else if n = 0L then deliver t output (Array (Some []))
      else
        t.stack <- { remaining = Int64.to_int n; reversed = [] } :: t.stack

let start_line t kind =
  t.mode <- Line {
    kind;
    start = t.position;
    text = Buffer.create 32;
    cr = false;
  }

let consume_byte t output position ch =
  match t.mode with
  | Await ->
      (match ch with
       | '+' -> start_line t Simple_line
       | '-' -> start_line t Error_line
       | ':' -> start_line t Integer_line
       | '$' -> start_line t Bulk_length
       | '*' -> start_line t Array_length
       | _ -> fail position "Prefisso RESP2 non valido")
  | Line line ->
      if line.cr then begin
        if ch <> '\n' then fail position "Atteso LF dopo CR";
        complete_line t output line
      end else if ch = '\r' then
        line.cr <- true
      else if ch = '\n' then
        fail position "LF senza CR precedente"
      else begin
        if Buffer.length line.text = Sys.max_string_length then
          fail position "Riga superiore al limite delle stringhe OCaml";
        Buffer.add_char line.text ch
      end
  | Bulk_cr b ->
      if ch <> '\r' then fail position "Atteso CR dopo il contenuto bulk";
      t.mode <- Bulk_lf b
  | Bulk_lf b ->
      if ch <> '\n' then fail position "Atteso LF dopo il contenuto bulk";
      t.mode <- Await;
      deliver t output (Bulk (Some (Buffer.contents b)))
  | Data _ -> assert false

let remember t error =
  t.failure <- Some error;
  (* Release partially accumulated data after a terminal error. *)
  t.mode <- Await;
  t.stack <- [];
  Result.Error error

let feed t fragment : (value list, error) result =
  match t.failure with
  | Some error -> Result.Error error
  | None ->
      if t.closed then begin
        if fragment = "" then Result.Ok []
        else remember t {
          position = t.position;
          description = "Dati ricevuti dopo finish";
        }
      end else begin
        let output = ref [] in
        let i = ref 0 in
        let length = String.length fragment in
        try
          while !i < length do
            match t.mode with
            | Data (b, remaining) ->
                let count = min remaining (length - !i) in
                if count > max_int - t.position then
                  fail t.position "Posizione assoluta non rappresentabile";
                Buffer.add_substring b fragment !i count;
                i := !i + count;
                t.position <- t.position + count;
                let remaining = remaining - count in
                t.mode <- if remaining = 0 then Bulk_cr b else Data (b, remaining)
            | _ ->
                if t.position = max_int then
                  fail t.position "Posizione assoluta non rappresentabile";
                let position = t.position in
                let ch = fragment.[!i] in
                incr i;
                t.position <- position + 1;
                consume_byte t output position ch
          done;
          Result.Ok (List.rev !output)
        with Decode_error error -> remember t error
      end

let finish t : (unit, error) result =
  match t.failure with
  | Some error -> Result.Error error
  | None ->
      match t.mode, t.stack with
      | Await, [] ->
          t.closed <- true;
          Result.Ok ()
      | mode, stack ->
          let description =
            match mode with
            | Line line when line.cr -> "Flusso troncato: manca LF dopo CR"
            | Line _ -> "Flusso troncato: riga senza terminatore CRLF"
            | Data (_, remaining) ->
                Printf.sprintf "Flusso troncato: mancano %d byte del contenuto bulk" remaining
            | Bulk_cr _ -> "Flusso troncato: manca CRLF dopo il contenuto bulk"
            | Bulk_lf _ -> "Flusso troncato: manca LF dopo il contenuto bulk"
            | Await ->
                match stack with
                | frame :: _ ->
                    Printf.sprintf "Flusso troncato: mancano %d elementi dell'array corrente" frame.remaining
                | [] -> assert false
          in
          remember t { position = t.position; description }
