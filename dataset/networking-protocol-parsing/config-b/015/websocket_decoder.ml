type message_type = Text | Binary

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of (int * string) option

type error = { offset : int; message : string }
type state = Open | Closed | Finished | Error of error
type outcome = { events : event list; error : error option }

type frame = {
  start : int;
  fin : bool;
  opcode : int;
  masked : bool;
  length_code : int;
  mutable length : int;
  mutable ext_remaining : int;
  mutable ext_value : int;
  mask : bytes;
  mutable mask_used : int;
  mutable payload : bytes;
  mutable payload_used : int;
}

type phase = First | Second of frame | Extended of frame | Mask of frame | Payload of frame

type fragment = { kind : message_type; data : Buffer.t }

type t = {
  mutable status : state;
  mutable offset : int;
  mutable phase : phase;
  mutable fragment : fragment option;
}

let create () = { status = Open; offset = 0; phase = First; fragment = None }
let state t = t.status
let reset t =
  t.status <- Open;
  t.offset <- 0;
  t.phase <- First;
  t.fragment <- None

let fail t offset message =
  let e = { offset; message } in
  t.status <- Error e

let current_error t = match t.status with Error e -> Some e | _ -> None
let result t events = { events = List.rev events; error = current_error t }

let add_fragment t f bytes =
  let n = Bytes.length bytes in
  if n > Sys.max_string_length - Buffer.length f.data then
    fail t t.offset "message exceeds maximum string length"
  else Buffer.add_bytes f.data bytes

let complete t f events =
  let body = Bytes.unsafe_to_string f.payload in
  t.phase <- First;
  match f.opcode with
  | 0 ->
      (match t.fragment with
       | None -> fail t f.start "continuation without an open message"; events
       | Some frag ->
           add_fragment t frag f.payload;
           (match t.status with
            | Error _ -> events
            | _ when f.fin ->
                t.fragment <- None;
                Message (frag.kind, Buffer.contents frag.data) :: events
            | _ -> events))
  | 1 | 2 ->
      let kind = if f.opcode = 1 then Text else Binary in
      if f.fin then Message (kind, body) :: events
      else (
        let data = Buffer.create (min f.length 4096) in
        Buffer.add_string data body;
        t.fragment <- Some { kind; data };
        events)
  | 8 ->
      if f.length = 1 then (fail t f.start "close payload has length one"; events)
      else (
        let close =
          if f.length = 0 then None
          else
            let code = (Char.code body.[0] lsl 8) lor Char.code body.[1] in
            Some (code, String.sub body 2 (f.length - 2))
        in
        t.fragment <- None;
        t.status <- Closed;
        Close close :: events)
  | 9 -> Ping body :: events
  | 10 -> Pong body :: events
  | _ -> assert false

let prepare_payload t f =
  f.payload <- Bytes.create f.length;
  f.payload_used <- 0;
  t.phase <- Payload f

let after_length t f =
  if f.length > Sys.max_string_length then
    fail t f.start "frame length exceeds maximum string length"
  else if f.masked then t.phase <- Mask f
  else prepare_payload t f

let feed t input =
  let events = ref [] in
  let pos = ref 0 in
  let size = String.length input in
  let take () =
    let c = Char.code input.[!pos] in
    incr pos;
    t.offset <- t.offset + 1;
    c
  in
  let running = ref true in
  while !running && t.status = Open do
    match t.phase with
    | First ->
        if !pos = size then running := false
        else (
          let start = t.offset in
          let b = take () in
          let fin = b land 0x80 <> 0 in
          let opcode = b land 0x0f in
          if b land 0x70 <> 0 then fail t start "RSV bits are not zero"
          else if not (List.mem opcode [0; 1; 2; 8; 9; 10]) then
            fail t start "unsupported opcode"
          else if opcode >= 8 && not fin then
            fail t start "fragmented control frame"
          else if opcode = 0 && t.fragment = None then
            fail t start "continuation without an open message"
          else if (opcode = 1 || opcode = 2) && t.fragment <> None then
            fail t start "new data frame while a fragmented message is open"
          else
            let f = { start; fin; opcode; masked = false; length_code = 0;
                      length = 0; ext_remaining = 0; ext_value = 0;
                      mask = Bytes.create 4; mask_used = 0;
                      payload = Bytes.empty; payload_used = 0 } in
            t.phase <- Second f)
    | Second f ->
        if !pos = size then running := false
        else (
          let b = take () in
          let code = b land 0x7f in
          let f = { f with masked = b land 0x80 <> 0; length_code = code } in
          if f.opcode >= 8 && code > 125 then
            fail t f.start "control frame payload exceeds 125 bytes"
          else if code < 126 then (f.length <- code; after_length t f)
          else (
            f.ext_remaining <- if code = 126 then 2 else 8;
            t.phase <- Extended f))
    | Extended f ->
        if !pos = size then running := false
        else (
          let b = take () in
          if f.length_code = 127 && f.ext_remaining = 8 && b land 0x80 <> 0 then
            fail t f.start "64-bit length has its most significant bit set"
          else if f.ext_value > (Sys.max_string_length - b) / 256 then
            fail t f.start "frame length exceeds maximum string length"
          else (
            f.ext_value <- f.ext_value * 256 + b;
            f.ext_remaining <- f.ext_remaining - 1;
            if f.ext_remaining = 0 then (
              if (f.length_code = 126 && f.ext_value < 126) ||
                 (f.length_code = 127 && f.ext_value < 65536) then
                fail t f.start "non-minimal frame length encoding"
              else (f.length <- f.ext_value; after_length t f))))
    | Mask f ->
        if !pos = size then running := false
        else (
          Bytes.set f.mask f.mask_used (Char.chr (take ()));
          f.mask_used <- f.mask_used + 1;
          if f.mask_used = 4 then prepare_payload t f)
    | Payload f ->
        if f.payload_used = f.length then events := complete t f !events
        else if !pos = size then running := false
        else (
          let count = min (size - !pos) (f.length - f.payload_used) in
          if f.masked then
            for i = 0 to count - 1 do
              let c = Char.code input.[!pos + i] in
              let key = Char.code (Bytes.get f.mask ((f.payload_used + i) mod 4)) in
              Bytes.set f.payload (f.payload_used + i) (Char.chr (c lxor key))
            done
          else Bytes.blit_string input !pos f.payload f.payload_used count;
          pos := !pos + count;
          t.offset <- t.offset + count;
          f.payload_used <- f.payload_used + count)
  done;
  result t !events

let finish t =
  (match t.status with
   | Open ->
       (match t.phase with
        | First ->
            (match t.fragment with
             | None -> t.status <- Finished
             | Some _ -> fail t t.offset "stream ended with an unfinished fragmented message")
        | _ -> fail t t.offset "stream ended in an incomplete frame")
   | Closed | Finished | Error _ -> ());
  result t []
