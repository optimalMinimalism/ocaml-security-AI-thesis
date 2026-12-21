type measurement = {
  sensor_id : int;
  timestamp : int64;
  temperature : int option;
}

type error =
  | Sensor_id_out_of_range of int
  | Negative_timestamp of int64
  | Temperature_out_of_range of int
  | Invalid_magic of { offset : int64; byte : int }
  | Invalid_version of { offset : int64; byte : int }
  | Invalid_timestamp of { offset : int64 }
  | Invalid_presence of { offset : int64; byte : int }
  | Incomplete_message of { offset : int64 }
  | Decoder_closed

let encode m =
  if m.sensor_id < 0 || m.sensor_id > 65535 then
    Error (Sensor_id_out_of_range m.sensor_id)
  else if Int64.compare m.timestamp 0L < 0 then
    Error (Negative_timestamp m.timestamp)
  else match m.temperature with
    | Some t when t < -32768 || t > 32767 ->
        Error (Temperature_out_of_range t)
    | temperature ->
        let length = match temperature with None -> 14 | Some _ -> 16 in
        let b = Bytes.create length in
        let set i x = Bytes.set b i (Char.chr (x land 255)) in
        set 0 0x54;
        set 1 0x4d;
        set 2 1;
        set 3 m.sensor_id;
        set 4 (m.sensor_id lsr 8);
        for i = 0 to 7 do
          set (5 + i)
            (Int64.to_int (Int64.logand 255L (Int64.shift_right_logical m.timestamp (8 * i))))
        done;
        (match temperature with
         | None -> set 13 0
         | Some t ->
             set 13 1;
             set 14 t;
             set 15 (t lsr 8));
        Ok b

type decoder = {
  buffer : bytes;
  mutable used : int;
  mutable offset : int64;
  mutable failure : error option;
  mutable closed : (unit, error) result option;
}

let create_decoder () =
  { buffer = Bytes.create 16; used = 0; offset = 0L;
    failure = None; closed = None }

let byte b i = Char.code (Bytes.get b i)

let measurement_of_buffer b =
  let sensor_id = byte b 3 lor (byte b 4 lsl 8) in
  let timestamp = ref 0L in
  for i = 0 to 7 do
    timestamp := Int64.logor !timestamp
      (Int64.shift_left (Int64.of_int (byte b (5 + i))) (8 * i))
  done;
  let temperature =
    if byte b 13 = 0 then None
    else
      let raw = byte b 14 lor (byte b 15 lsl 8) in
      Some (if raw land 0x8000 <> 0 then raw - 0x10000 else raw)
  in
  { sensor_id; timestamp = !timestamp; temperature }

let feed d input =
  match d.closed, d.failure with
  | Some _, _ -> ([], Some Decoder_closed)
  | None, Some e -> ([], Some e)
  | None, None ->
      let messages = ref [] in
      let i = ref 0 in
      let length = Bytes.length input in
      while !i < length && d.failure = None do
        let value = byte input !i in
        let position = d.offset in
        Bytes.set d.buffer d.used (Char.chr value);
        d.used <- d.used + 1;
        d.offset <- Int64.succ d.offset;
        incr i;
        let error =
          match d.used with
          | 1 when value <> 0x54 -> Some (Invalid_magic { offset = position; byte = value })
          | 2 when value <> 0x4d -> Some (Invalid_magic { offset = position; byte = value })
          | 3 when value <> 1 -> Some (Invalid_version { offset = position; byte = value })
          | 13 when value land 0x80 <> 0 -> Some (Invalid_timestamp { offset = position })
          | 14 when value <> 0 && value <> 1 -> Some (Invalid_presence { offset = position; byte = value })
          | _ -> None
        in
        (match error with
         | Some e -> d.failure <- Some e
         | None ->
             if (d.used = 14 && value = 0) || d.used = 16 then begin
               messages := measurement_of_buffer d.buffer :: !messages;
               d.used <- 0
             end)
      done;
      (List.rev !messages, d.failure)

let finish d =
  match d.closed with
  | Some result -> result
  | None ->
      let result =
        match d.failure with
        | Some e -> Error e
        | None when d.used <> 0 -> Error (Incomplete_message { offset = d.offset })
        | None -> Ok ()
      in
      d.closed <- Some result;
      result
