type message_type = Text | Binary

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of { code : int option; reason : string }

type error_kind =
  | Reserved_bits
  | Unsupported_opcode of int
  | Fragmented_control
  | Control_payload_too_large
  | Unexpected_continuation
  | Message_already_open
  | Invalid_64_bit_length
  | Nonminimal_length
  | Length_not_representable
  | Message_too_large
  | Invalid_close_payload
  | Incomplete_frame
  | Unfinished_message

type error = { offset : int; kind : error_kind }
type status = Open | Closed | Finished | Failed of error

type state = {
  status : status;
  offset : int;
  frame_in_progress : bool;
  message_in_progress : bool;
}

type outcome = { events : event list; error : error option }

type frame = {
  start : int;
  fin : bool;
  opcode : int;
  mutable masked : bool;
  mask : bytes;
  mutable length : int;
  mutable used : int;
  payload : Buffer.t;
}

type parser =
  | First
  | Second of frame
  | Extended of frame * int * int * int64
  | Mask of frame * int
  | Payload of frame

type t = {
  mutable status : status;
  mutable offset : int;
  mutable parser : parser;
  mutable message : (message_type * Buffer.t) option;
}

let create () =
  { status = Open; offset = 0; parser = First; message = None }

let reset t =
  t.status <- Open;
  t.offset <- 0;
  t.parser <- First;
  t.message <- None

let state t : state =
  { status = t.status;
    offset = t.offset;
    frame_in_progress = (match t.parser with First -> false | _ -> true);
    message_in_progress = Option.is_some t.message }

let fail t offset kind =
  t.status <- Failed { offset; kind };
  t.parser <- First;
  t.message <- None

let terminal_error t =
  match t.status with Failed e -> Some e | _ -> None

let is_control f = f.opcode land 8 <> 0

let complete t f emit =
  let data = Buffer.contents f.payload in
  t.parser <- First;
  match f.opcode with
  | 0 ->
      (match t.message with
       | None -> fail t f.start Unexpected_continuation
       | Some (kind, contents) ->
           if String.length data > Sys.max_string_length - Buffer.length contents
           then fail t f.start Message_too_large
           else begin
             Buffer.add_string contents data;
             if f.fin then begin
               t.message <- None;
               emit (Message (kind, Buffer.contents contents))
             end
           end)
  | 1 | 2 ->
      let kind = if f.opcode = 1 then Text else Binary in
      if f.fin then emit (Message (kind, data))
      else t.message <- Some (kind, f.payload)
  | 8 ->
      let n = String.length data in
      if n = 1 then fail t f.start Invalid_close_payload
      else begin
        let code, reason =
          if n = 0 then None, ""
          else
            Some ((Char.code data.[0] lsl 8) lor Char.code data.[1]),
            String.sub data 2 (n - 2)
        in
        t.message <- None;
        t.status <- Closed;
        emit (Close { code; reason })
      end
  | 9 -> emit (Ping data)
  | 10 -> emit (Pong data)
  | opcode -> fail t f.start (Unsupported_opcode opcode)

let start_payload t f emit =
  if f.length = 0 then complete t f emit
  else t.parser <- Payload f

let length_ready t f length_offset length emit =
  if Int64.compare length (Int64.of_int Sys.max_string_length) > 0 then
    fail t length_offset Length_not_representable
  else begin
    f.length <- Int64.to_int length;
    if is_control f && f.length > 125 then
      fail t length_offset Control_payload_too_large
    else if f.opcode = 8 && f.length = 1 then
      fail t length_offset Invalid_close_payload
    else
      match f.opcode, t.message with
      | 0, Some (_, contents)
        when f.length > Sys.max_string_length - Buffer.length contents ->
          fail t length_offset Message_too_large
      | _ ->
          if f.masked then t.parser <- Mask (f, 0)
          else start_payload t f emit
  end

let consume t position byte emit =
  match t.parser with
  | First ->
      let fin = byte land 0x80 <> 0 in
      let opcode = byte land 0x0f in
      if byte land 0x70 <> 0 then fail t position Reserved_bits
      else if not (List.mem opcode [0; 1; 2; 8; 9; 10]) then
        fail t position (Unsupported_opcode opcode)
      else if opcode land 8 <> 0 && not fin then
        fail t position Fragmented_control
      else if opcode = 0 && Option.is_none t.message then
        fail t position Unexpected_continuation
      else if (opcode = 1 || opcode = 2) && Option.is_some t.message then
        fail t position Message_already_open
      else
        t.parser <- Second {
          start = position; fin; opcode; masked = false;
          mask = Bytes.create 4; length = 0; used = 0;
          payload = Buffer.create 128;
        }
  | Second f ->
      f.masked <- byte land 0x80 <> 0;
      let length = byte land 0x7f in
      if is_control f && length > 125 then
        fail t position Control_payload_too_large
      else if length < 126 then
        length_ready t f position (Int64.of_int length) emit
      else
        let count = if length = 126 then 2 else 8 in
        t.parser <- Extended (f, count, 0, 0L)
  | Extended (f, count, read, value) ->
      if count = 8 && read = 0 && byte land 0x80 <> 0 then
        fail t position Invalid_64_bit_length
      else begin
        let value = Int64.logor (Int64.shift_left value 8) (Int64.of_int byte) in
        if read + 1 < count then
          t.parser <- Extended (f, count, read + 1, value)
        else if (count = 2 && Int64.compare value 126L < 0)
             || (count = 8 && Int64.compare value 65536L < 0) then
          fail t position Nonminimal_length
        else length_ready t f position value emit
      end
  | Mask (f, index) ->
      Bytes.set f.mask index (Char.chr byte);
      if index = 3 then start_payload t f emit
      else t.parser <- Mask (f, index + 1)
  | Payload f ->
      let decoded =
        if f.masked then byte lxor Char.code (Bytes.get f.mask (f.used land 3))
        else byte
      in
      Buffer.add_char f.payload (Char.chr decoded);
      f.used <- f.used + 1;
      if f.used = f.length then complete t f emit

let feed t input =
  let events = ref [] in
  let emit event = events := event :: !events in
  let index = ref 0 in
  let size = String.length input in
  while !index < size && t.status = Open do
    let position = t.offset in
    let byte = Char.code input.[!index] in
    incr index;
    t.offset <- t.offset + 1;
    consume t position byte emit
  done;
  { events = List.rev !events; error = terminal_error t }

let finish t =
  (match t.status with
   | Closed | Finished | Failed _ -> ()
   | Open ->
       match t.parser with
       | Second _ | Extended _ | Mask _ | Payload _ ->
           fail t t.offset Incomplete_frame
       | First ->
           if Option.is_some t.message then fail t t.offset Unfinished_message
           else t.status <- Finished);
  { events = []; error = terminal_error t }
