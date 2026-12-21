type measurement = {
  sensor_id : int;
  timestamp : int64;
  temperature : int option;
}

type error_kind =
  | Sensor_id_out_of_range of int
  | Negative_timestamp of int64
  | Temperature_out_of_range of int
  | Invalid_magic of { expected : int; actual : int }
  | Unsupported_version of int
  | Timestamp_out_of_range
  | Invalid_presence of int
  | Incomplete_message of { received : int; expected : int }
  | Decoder_closed

type error = {
  kind : error_kind;
  offset : int64 option;
}

let set_byte bytes index value =
  Bytes.set bytes index (Char.chr (value land 0xff))

let get_byte bytes index = Char.code (Bytes.get bytes index)

let encode (m : measurement) =
  let reject kind = Error { kind; offset = None } in
  if m.sensor_id < 0 || m.sensor_id > 65535 then
    reject (Sensor_id_out_of_range m.sensor_id)
  else if Int64.compare m.timestamp 0L < 0 then
    reject (Negative_timestamp m.timestamp)
  else
    match m.temperature with
    | Some t when t < -32768 || t > 32767 ->
        reject (Temperature_out_of_range t)
    | temperature ->
        let length = match temperature with None -> 14 | Some _ -> 16 in
        let bytes = Bytes.create length in
        Bytes.set bytes 0 'T';
        Bytes.set bytes 1 'M';
        set_byte bytes 2 1;
        set_byte bytes 3 m.sensor_id;
        set_byte bytes 4 (m.sensor_id lsr 8);
        for i = 0 to 7 do
          let byte =
            Int64.(to_int (logand (shift_right_logical m.timestamp (8 * i)) 255L))
          in
          set_byte bytes (5 + i) byte
        done;
        (match temperature with
        | None -> set_byte bytes 13 0
        | Some t ->
            set_byte bytes 13 1;
            let unsigned = if t < 0 then t + 65536 else t in
            set_byte bytes 14 unsigned;
            set_byte bytes 15 (unsigned lsr 8));
        Ok bytes

type decoder = {
  buffer : bytes;
  mutable received : int;
  mutable expected : int;
  mutable position : int64;
  mutable failure : error option;
  mutable closed : bool;
}

let create_decoder () = {
  buffer = Bytes.create 16;
  received = 0;
  expected = 14;
  position = 0L;
  failure = None;
  closed = false;
}

let at_position decoder kind =
  { kind; offset = Some decoder.position }

let validate_byte index value =
  match index with
  | 0 when value <> Char.code 'T' ->
      Some (Invalid_magic { expected = Char.code 'T'; actual = value })
  | 1 when value <> Char.code 'M' ->
      Some (Invalid_magic { expected = Char.code 'M'; actual = value })
  | 2 when value <> 1 -> Some (Unsupported_version value)
  | 12 when value land 0x80 <> 0 -> Some Timestamp_out_of_range
  | 13 when value <> 0 && value <> 1 -> Some (Invalid_presence value)
  | _ -> None

let decode_complete buffer =
  let sensor_id = get_byte buffer 3 lor (get_byte buffer 4 lsl 8) in
  let timestamp = ref 0L in
  for i = 0 to 7 do
    timestamp := Int64.logor !timestamp
      (Int64.shift_left (Int64.of_int (get_byte buffer (5 + i))) (8 * i))
  done;
  let temperature =
    if get_byte buffer 13 = 0 then None
    else
      let unsigned = get_byte buffer 14 lor (get_byte buffer 15 lsl 8) in
      Some (if unsigned land 0x8000 <> 0 then unsigned - 65536 else unsigned)
  in
  { sensor_id; timestamp = !timestamp; temperature }

let feed decoder fragment =
  if decoder.closed then
    ([], Some (at_position decoder Decoder_closed))
  else
    match decoder.failure with
    | Some error -> ([], Some error)
    | None ->
        let completed = ref [] in
        let cursor = ref 0 in
        while !cursor < Bytes.length fragment && decoder.failure = None do
          let value = get_byte fragment !cursor in
          let index = decoder.received in
          let invalid = validate_byte index value in
          (match invalid with
          | Some kind ->
              decoder.failure <- Some (at_position decoder kind)
          | None ->
              set_byte decoder.buffer index value;
              decoder.received <- index + 1;
              if index = 13 && value = 1 then decoder.expected <- 16;
              if decoder.received = decoder.expected then begin
                completed := decode_complete decoder.buffer :: !completed;
                decoder.received <- 0;
                decoder.expected <- 14
              end);
          decoder.position <- Int64.succ decoder.position;
          incr cursor
        done;
        (List.rev !completed, decoder.failure)

let finish decoder =
  if decoder.closed then Error (at_position decoder Decoder_closed)
  else begin
    decoder.closed <- true;
    match decoder.failure with
    | Some error -> Error error
    | None when decoder.received = 0 -> Ok ()
    | None ->
        Error (at_position decoder
          (Incomplete_message {
            received = decoder.received;
            expected = decoder.expected;
          }))
  end
