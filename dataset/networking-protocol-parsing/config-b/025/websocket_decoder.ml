type message_type = Text | Binary

type close_info = {
  code : int option;
  reason : string;
}

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of close_info

type error_reason =
  | Invalid_frame of string
  | Length_not_representable
  | Message_too_large
  | Incomplete_frame
  | Unfinished_message

type error = {
  offset : int64;
  reason : error_reason;
}

type status = Running | Closed | Finished | Failed of error

type state = {
  offset : int64;
  status : status;
  partial_frame : bool;
  fragmented_message : message_type option;
}

type outcome = {
  events : event list;
  error : error option;
}

type frame = {
  fin : bool;
  opcode : int;
  length : int;
  mask : string option;
  mutable read : int;
  destination : Buffer.t;
}

type phase = Header | Payload of frame

type t = {
  mutable position : int64;
  mutable terminal : status;
  mutable phase : phase;
  header : bytes;
  mutable header_used : int;
  mutable header_needed : int;
  mutable frame_start : int64;
  mutable message_kind : message_type option;
  message : Buffer.t;
}

let create () = {
  position = 0L;
  terminal = Running;
  phase = Header;
  header = Bytes.create 14;
  header_used = 0;
  header_needed = 2;
  frame_start = 0L;
  message_kind = None;
  message = Buffer.create 256;
}

let running d =
  match d.terminal with Running -> true | _ -> false

let state d = {
  offset = d.position;
  status = d.terminal;
  partial_frame = (match d.phase with
    | Header -> d.header_used <> 0
    | Payload _ -> true);
  fragmented_message = d.message_kind;
}

let outcome d events = {
  events;
  error = (match d.terminal with Failed e -> Some e | _ -> None);
}

let fail d offset reason =
  if running d then d.terminal <- Failed { offset; reason }

let bad_frame d text =
  fail d d.frame_start (Invalid_frame text)

let byte d i = Char.code (Bytes.get d.header i)

let reset_header d =
  d.phase <- Header;
  d.header_used <- 0;
  d.header_needed <- 2

let complete_frame d f emit =
  reset_header d;
  match f.opcode with
  | 0 | 1 | 2 ->
      if f.fin then begin
        let kind =
          match f.opcode, d.message_kind with
          | 1, _ -> Text
          | 2, _ -> Binary
          | 0, Some kind -> kind
          | _ -> assert false
        in
        let payload = Buffer.contents d.message in
        d.message_kind <- None;
        Buffer.reset d.message;
        emit (Message (kind, payload))
      end
  | 9 -> emit (Ping (Buffer.contents f.destination))
  | 10 -> emit (Pong (Buffer.contents f.destination))
  | 8 ->
      let payload = Buffer.contents f.destination in
      let info =
        if f.length = 0 then { code = None; reason = "" }
        else {
          code = Some ((Char.code payload.[0] lsl 8)
                       lor Char.code payload.[1]);
          reason = String.sub payload 2 (f.length - 2);
        }
      in
      d.message_kind <- None;
      Buffer.reset d.message;
      emit (Close info);
      d.terminal <- Closed
  | _ -> assert false

(* Validation available as soon as the first two header bytes arrive. *)
let inspect_prefix d =
  let first = byte d 0 in
  let opcode = first land 15 in
  let fin = first land 128 <> 0 in
  let marker = byte d 1 land 127 in
  let control = opcode >= 8 in
  if first land 112 <> 0 then
    bad_frame d "bit RSV non nulli"
  else if not (List.mem opcode [0; 1; 2; 8; 9; 10]) then
    bad_frame d "opcode non supportato"
  else if control && not fin then
    bad_frame d "frame di controllo frammentato"
  else if control && marker > 125 then
    bad_frame d "payload di controllo oltre 125 byte"
  else if opcode = 0 && d.message_kind = None then
    bad_frame d "continuazione senza messaggio aperto"
  else if (opcode = 1 || opcode = 2) && d.message_kind <> None then
    bad_frame d "nuovo messaggio durante un messaggio frammentato"
  else begin
    let extended = if marker = 126 then 2 else if marker = 127 then 8 else 0 in
    let masked = byte d 1 land 128 <> 0 in
    d.header_needed <- 2 + extended + (if masked then 4 else 0)
  end

let begin_payload d emit =
  let first = byte d 0 in
  let opcode = first land 15 in
  let fin = first land 128 <> 0 in
  let marker = byte d 1 land 127 in
  let extended = if marker = 126 then 2 else if marker = 127 then 8 else 0 in
  if marker = 127 && byte d 2 land 128 <> 0 then
    bad_frame d "bit più significativo della lunghezza a 64 bit impostato"
  else begin
    let length64 =
      if extended = 0 then Int64.of_int marker
      else begin
        let n = ref 0L in
        for i = 2 to 1 + extended do
          n := Int64.logor (Int64.shift_left !n 8) (Int64.of_int (byte d i))
        done;
        !n
      end
    in
    if (marker = 126 && Int64.compare length64 126L < 0)
       || (marker = 127 && Int64.compare length64 65536L < 0) then
      bad_frame d "lunghezza non codificata nella forma minima"
    else if Int64.compare length64 (Int64.of_int Sys.max_string_length) > 0 then
      fail d d.frame_start Length_not_representable
    else begin
      let length = Int64.to_int length64 in
      if opcode = 8 && length = 1 then
        bad_frame d "payload Close di un solo byte"
      else if opcode < 8
              && length > Sys.max_string_length - Buffer.length d.message then
        fail d d.frame_start Message_too_large
      else begin
        let mask =
          if byte d 1 land 128 = 0 then None
          else Some (Bytes.sub_string d.header (2 + extended) 4)
        in
        let destination =
          if opcode < 8 then begin
            if opcode = 1 || opcode = 2 then begin
              Buffer.reset d.message;
              if not fin then
                d.message_kind <- Some (if opcode = 1 then Text else Binary)
            end;
            d.message
          end else Buffer.create (min length 125)
        in
        let f = { fin; opcode; length; mask; read = 0; destination } in
        d.phase <- Payload f;
        if length = 0 then complete_frame d f emit
      end
    end
  end

let consume d c emit =
  match d.phase with
  | Header ->
      if d.header_used = 0 then d.frame_start <- Int64.pred d.position;
      Bytes.set d.header d.header_used c;
      d.header_used <- d.header_used + 1;
      if d.header_used = 2 then inspect_prefix d;
      if running d && d.header_used = d.header_needed then
        begin_payload d emit
  | Payload f ->
      let decoded =
        match f.mask with
        | None -> c
        | Some mask ->
            Char.chr (Char.code c lxor Char.code mask.[f.read land 3])
      in
      Buffer.add_char f.destination decoded;
      f.read <- f.read + 1;
      if f.read = f.length then complete_frame d f emit

let feed d input =
  let events = ref [] in
  let emit e = events := e :: !events in
  let i = ref 0 in
  while !i < String.length input && running d do
    let c = input.[!i] in
    incr i;
    d.position <- Int64.succ d.position;
    consume d c emit
  done;
  outcome d (List.rev !events)

let finish d =
  if running d then begin
    let incomplete =
      match d.phase with Header -> d.header_used <> 0 | Payload _ -> true
    in
    if incomplete then fail d d.position Incomplete_frame
    else if d.message_kind <> None then fail d d.position Unfinished_message
    else d.terminal <- Finished
  end;
  outcome d []

let reset d =
  d.position <- 0L;
  d.terminal <- Running;
  reset_header d;
  Bytes.fill d.header 0 (Bytes.length d.header) '\000';
  d.frame_start <- 0L;
  d.message_kind <- None;
  Buffer.reset d.message
