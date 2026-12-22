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

type state =
  | Await_value
  | Line of line_kind * int * Buffer.t * bool
  | Bulk_data of Buffer.t * int
  | Bulk_cr of string
  | Bulk_lf of string

type frame = {
  remaining : int;
  reversed : value list;
}

type t = {
  mutable position : int;
  mutable state : state;
  mutable frames : frame list;
  mutable failure : error option;
  mutable finished : bool;
}

exception Invalid_input of error

let create () = {
  position = 0;
  state = Await_value;
  frames = [];
  failure = None;
  finished = false;
}

let invalid position description =
  raise (Invalid_input { position; description })

(* Completion of an element can also complete its enclosing arrays. *)
let rec deliver t emitted value =
  match t.frames with
  | [] -> emitted := value :: !emitted
  | frame :: rest ->
      let reversed = value :: frame.reversed in
      if frame.remaining = 1 then begin
        t.frames <- rest;
        deliver t emitted (Array (Some (List.rev reversed)))
      end else
        t.frames <-
          { remaining = frame.remaining - 1; reversed } :: rest

let decimal position text =
  let length = String.length text in
  if length = 0 then invalid position "Numero decimale mancante";
  let first = if text.[0] = '-' then 1 else 0 in
  if first = length then invalid position "Cifre mancanti dopo il segno";
  for i = first to length - 1 do
    match text.[i] with
    | '0' .. '9' -> ()
    | _ -> invalid (position + i) "Carattere non valido nel numero decimale"
  done;
  try Int64.of_string text with
  | Failure _ -> invalid position "Numero fuori dall'intervallo int64"

let length_value position text maximum =
  let value = decimal position text in
  if Int64.compare value (-1L) < 0 then
    invalid position "Lunghezza negativa diversa da -1";
  if Int64.compare value (Int64.of_int maximum) > 0 then
    invalid position "Lunghezza superiore al limite della piattaforma";
  Int64.to_int value

let complete_line t emitted kind position text =
  t.state <- Await_value;
  match kind with
  | Simple_line -> deliver t emitted (Simple text)
  | Error_line -> deliver t emitted (Error text)
  | Integer_line -> deliver t emitted (Integer (decimal position text))
  | Bulk_length ->
      let length = length_value position text Sys.max_string_length in
      if length = -1 then deliver t emitted (Bulk None)
      else if length = 0 then t.state <- Bulk_cr ""
      else t.state <- Bulk_data (Buffer.create (min length 4096), length)
  | Array_length ->
      let length = length_value position text max_int in
      if length = -1 then deliver t emitted (Array None)
      else if length = 0 then deliver t emitted (Array (Some []))
      else t.frames <- { remaining = length; reversed = [] } :: t.frames

let consume t emitted byte =
  match t.state with
  | Await_value ->
      let kind =
        match byte with
        | '+' -> Simple_line
        | '-' -> Error_line
        | ':' -> Integer_line
        | '$' -> Bulk_length
        | '*' -> Array_length
        | _ -> invalid t.position "Prefisso RESP2 non valido"
      in
      t.state <- Line (kind, t.position + 1, Buffer.create 32, false)
  | Line (kind, position, buffer, saw_cr) ->
      if saw_cr then begin
        if byte <> '\n' then
          invalid t.position "LF atteso dopo CR";
        complete_line t emitted kind position (Buffer.contents buffer)
      end else begin
        match byte with
        | '\r' -> t.state <- Line (kind, position, buffer, true)
        | '\n' -> invalid t.position "LF senza CR precedente"
        | _ -> Buffer.add_char buffer byte
      end
  | Bulk_data (buffer, remaining) ->
      Buffer.add_char buffer byte;
      if remaining = 1 then t.state <- Bulk_cr (Buffer.contents buffer)
      else t.state <- Bulk_data (buffer, remaining - 1)
  | Bulk_cr contents ->
      if byte <> '\r' then
        invalid t.position "CR atteso dopo il contenuto bulk";
      t.state <- Bulk_lf contents
  | Bulk_lf contents ->
      if byte <> '\n' then
        invalid t.position "LF atteso dopo il contenuto bulk";
      t.state <- Await_value;
      deliver t emitted (Bulk (Some contents))

let remember t error =
  t.failure <- Some error;
  (* Rilascia anche i dati incompleti, che non saranno più utilizzati. *)
  t.frames <- [];
  t.state <- Await_value;
  Result.Error error

let feed t fragment =
  match t.failure with
  | Some error -> Result.Error error
  | None ->
      if t.finished then begin
        if String.length fragment = 0 then Result.Ok []
        else remember t {
          position = t.position;
          description = "Dati ricevuti dopo finish";
        }
      end else begin
        let emitted = ref [] in
        try
          String.iter (fun byte ->
            consume t emitted byte;
            t.position <- t.position + 1
          ) fragment;
          Result.Ok (List.rev !emitted)
        with Invalid_input error -> remember t error
      end

let finish t =
  match t.failure with
  | Some error -> Result.Error error
  | None ->
      match t.state, t.frames with
      | Await_value, [] ->
          t.finished <- true;
          Result.Ok ()
      | _ ->
          remember t {
            position = t.position;
            description = "Fine del flusso durante un valore RESP2 troncato";
          }
