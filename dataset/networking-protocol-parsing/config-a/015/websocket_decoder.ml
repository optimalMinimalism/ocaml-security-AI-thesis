type message_type = Text | Binary

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of (int * string) option

type error = { offset : int; reason : string }
type state = Open | Closed | Finished | Error of error
type outcome = { events : event list; error : error option }

type frame = {
  fin : bool;
  opcode : int;
  length : int;
  mask : string option;
  payload : bytes;
  mutable received : int;
}

type phase = Header | Payload of frame

type t = {
  mutable status : state;
  mutable offset : int;
  header : bytes;
  mutable header_len : int;
  mutable header_needed : int;
  mutable phase : phase;
  mutable fragment : (message_type * Buffer.t) option;
}

let create () = {
  status = Open; offset = 0; header = Bytes.create 14;
  header_len = 0; header_needed = 2; phase = Header; fragment = None;
}

let state t = t.status

let reset t =
  t.status <- Open;
  t.offset <- 0;
  t.header_len <- 0;
  t.header_needed <- 2;
  t.phase <- Header;
  t.fragment <- None

let fail t offset reason =
  let e = { offset; reason } in
  t.status <- Error e;
  e

let byte b i = Char.code (Bytes.get b i)

let feed t input =
  let events = ref [] in
  let pos = ref 0 in
  let input_len = String.length input in
  let emit e = events := e :: !events in
  let complete f =
    let data = Bytes.unsafe_to_string f.payload in
    t.phase <- Header;
    t.header_len <- 0;
    t.header_needed <- 2;
    match f.opcode with
    | 0 ->
        (match t.fragment with
         | None -> assert false
         | Some (kind, buf) ->
             if String.length data > Sys.max_string_length - Buffer.length buf then
               ignore (fail t t.offset "message exceeds maximum string length")
             else begin
               Buffer.add_string buf data;
               if f.fin then begin
                 emit (Message (kind, Buffer.contents buf));
                 t.fragment <- None
               end
             end)
    | 1 | 2 ->
        let kind = if f.opcode = 1 then Text else Binary in
        if f.fin then emit (Message (kind, data))
        else begin
          let buf = Buffer.create (min f.length 4096) in
          Buffer.add_string buf data;
          t.fragment <- Some (kind, buf)
        end
    | 8 ->
        if f.length = 1 then
          ignore (fail t (t.offset - 1) "close payload has one byte")
        else begin
          let close =
            if f.length = 0 then None
            else Some ((Char.code data.[0] lsl 8) lor Char.code data.[1],
                       String.sub data 2 (f.length - 2))
          in
          emit (Close close);
          t.fragment <- None;
          t.status <- Closed
        end
    | 9 -> emit (Ping data)
    | 10 -> emit (Pong data)
    | _ -> assert false
  in
  let parse_header () =
    let b0 = byte t.header 0 and b1 = byte t.header 1 in
    let fin = b0 land 128 <> 0 and opcode = b0 land 15 in
    let masked = b1 land 128 <> 0 and marker = b1 land 127 in
    let start = t.offset - t.header_len in
    let ext = if marker = 126 then 2 else if marker = 127 then 8 else 0 in
    let reject at reason = ignore (fail t at reason) in
    if b0 land 112 <> 0 then reject start "RSV bits are not zero"
    else if not (List.mem opcode [0; 1; 2; 8; 9; 10]) then reject start "unsupported opcode"
    else if opcode >= 8 && not fin then reject start "fragmented control frame"
    else if opcode >= 8 && marker > 125 then reject (start + 1) "control payload exceeds 125 bytes"
    else if opcode = 0 && t.fragment = None then reject start "continuation without an open message"
    else if (opcode = 1 || opcode = 2) && t.fragment <> None then reject start "new message while a fragmented message is open"
    else if ext = 8 && byte t.header 2 land 128 <> 0 then reject (start + 2) "invalid 64-bit length"
    else begin
      let length = ref 0 in
      let overflow = ref false in
      if ext = 0 then length := marker
      else for i = 2 to 1 + ext do
        let b = byte t.header i in
        if !length > (Sys.max_string_length - b) / 256 then overflow := true
        else if not !overflow then length := !length * 256 + b
      done;
      if !overflow then reject (start + 2) "payload exceeds maximum string length"
      else if (marker = 126 && !length < 126) || (marker = 127 && !length < 65536) then
        reject (start + 1) "non-minimal payload length"
      else begin
        let mask = if masked then Some (Bytes.sub_string t.header (2 + ext) 4) else None in
        let f = { fin; opcode; length = !length; mask;
                  payload = Bytes.create !length; received = 0 } in
        t.phase <- Payload f;
        if f.length = 0 then complete f
      end
    end
  in
  while !pos < input_len && t.status = Open do
    match t.phase with
    | Header ->
        let n = min (input_len - !pos) (t.header_needed - t.header_len) in
        Bytes.blit_string input !pos t.header t.header_len n;
        pos := !pos + n;
        t.offset <- t.offset + n;
        t.header_len <- t.header_len + n;
        if t.header_len = 2 && t.header_needed = 2 then begin
          let b1 = byte t.header 1 in
          let marker = b1 land 127 in
          t.header_needed <- 2 + (if marker = 126 then 2 else if marker = 127 then 8 else 0)
                             + (if b1 land 128 <> 0 then 4 else 0)
        end;
        if t.header_len = t.header_needed then parse_header ()
    | Payload f ->
        let n = min (input_len - !pos) (f.length - f.received) in
        for i = 0 to n - 1 do
          let c = Char.code input.[!pos + i] in
          let c = match f.mask with None -> c | Some m -> c lxor Char.code m.[(f.received + i) mod 4] in
          Bytes.set f.payload (f.received + i) (Char.chr c)
        done;
        pos := !pos + n;
        t.offset <- t.offset + n;
        f.received <- f.received + n;
        if f.received = f.length then complete f
  done;
  { events = List.rev !events; error = (match t.status with Error e -> Some e | _ -> None) }

let finish t =
  let error = match t.status with
    | Error e -> Some e
    | Closed | Finished -> None
    | Open ->
        if t.header_len <> 0 || (match t.phase with Payload _ -> true | Header -> false) then
          Some (fail t t.offset "incomplete frame at end of stream")
        else if t.fragment <> None then
          Some (fail t t.offset "fragmented message at end of stream")
        else begin t.status <- Finished; None end
  in
  { events = []; error }
