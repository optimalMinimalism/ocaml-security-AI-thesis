type measurement = {
  sensor_id : int;
  timestamp : int64;
  temperature : int option;
}

type error_kind =
  | Sensor_id_out_of_range of int
  | Negative_timestamp of int64
  | Temperature_out_of_range of int
  | Invalid_prefix of int
  | Unsupported_version of int
  | Timestamp_out_of_range
  | Invalid_presence of int
  | Incomplete_message
  | Decoder_closed

type error = {
  kind : error_kind;
  offset : int64 option;
}

type status =
  | Active
  | Failed of error
  | Closed of (unit, error) result

type decoder = {
  buffer : bytes;
  mutable used : int;
  mutable offset : int64;
  mutable status : status;
}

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
        let b = Bytes.create length in
        let put i v = Bytes.set b i (Char.chr (v land 255)) in
        Bytes.set b 0 'T';
        Bytes.set b 1 'M';
        put 2 1;
        put 3 m.sensor_id;
        put 4 (m.sensor_id lsr 8);
        for i = 0 to 7 do
          put (5 + i)
            (Int64.to_int
               (Int64.logand
                  (Int64.shift_right_logical m.timestamp (8 * i)) 255L))
        done;
        (match temperature with
         | None -> put 13 0
         | Some t ->
             put 13 1;
             let unsigned = if t < 0 then t + 65536 else t in
             put 14 unsigned;
             put 15 (unsigned lsr 8));
        Ok b

let create_decoder () =
  { buffer = Bytes.create 16; used = 0; offset = 0L; status = Active }

let read_measurement d =
  let byte i = Char.code (Bytes.get d.buffer i) in
  let sensor_id = byte 3 lor (byte 4 lsl 8) in
  let timestamp = ref 0L in
  for i = 0 to 7 do
    timestamp :=
      Int64.logor !timestamp (Int64.shift_left (Int64.of_int (byte (5 + i))) (8 * i))
  done;
  let temperature =
    if byte 13 = 0 then None
    else
      let unsigned = byte 14 lor (byte 15 lsl 8) in
      Some (if unsigned >= 32768 then unsigned - 65536 else unsigned)
  in
  { sensor_id; timestamp = !timestamp; temperature }

let invalid_byte position value =
  match position with
  | 0 when value <> Char.code 'T' -> Some (Invalid_prefix value)
  | 1 when value <> Char.code 'M' -> Some (Invalid_prefix value)
  | 2 when value <> 1 -> Some (Unsupported_version value)
  | 12 when value land 128 <> 0 -> Some Timestamp_out_of_range
  | 13 when value <> 0 && value <> 1 -> Some (Invalid_presence value)
  | _ -> None

let feed d fragment =
  match d.status with
  | Closed _ ->
      ([], Some { kind = Decoder_closed; offset = Some d.offset })
  | Failed error -> ([], Some error)
  | Active ->
      let messages = ref [] in
      let failure = ref None in
      let index = ref 0 in
      let length = Bytes.length fragment in
      while !index < length && !failure = None do
        let value = Char.code (Bytes.get fragment !index) in
        let position = d.used in
        let byte_offset = d.offset in
        incr index;
        d.offset <- Int64.succ d.offset;
        match invalid_byte position value with
        | Some kind ->
            let error = { kind; offset = Some byte_offset } in
            d.status <- Failed error;
            failure := Some error
        | None ->
            Bytes.set d.buffer position (Char.chr value);
            d.used <- position + 1;
            let complete =
              d.used = 16
              || (d.used = 14 && Bytes.get d.buffer 13 = '\000')
            in
            if complete then begin
              messages := read_measurement d :: !messages;
              d.used <- 0
            end
      done;
      (List.rev !messages, !failure)

let finish d =
  match d.status with
  | Closed result -> result
  | Failed error ->
      let result = Error error in
      d.status <- Closed result;
      result
  | Active ->
      let result =
        if d.used = 0 then Ok ()
        else Error { kind = Incomplete_message; offset = Some d.offset }
      in
      d.status <- Closed result;
      result

let string_of_error error =
  let description =
    match error.kind with
    | Sensor_id_out_of_range n ->
        Printf.sprintf "sensor_id non rappresentabile: %d" n
    | Negative_timestamp n ->
        Printf.sprintf "timestamp negativo: %Ld" n
    | Temperature_out_of_range n ->
        Printf.sprintf "temperatura non rappresentabile: %d" n
    | Invalid_prefix n ->
        Printf.sprintf "prefisso non valido: byte 0x%02X" n
    | Unsupported_version n ->
        Printf.sprintf "versione non supportata: %d" n
    | Timestamp_out_of_range -> "timestamp non rappresentabile come int64 non negativo"
    | Invalid_presence n -> Printf.sprintf "byte presenza non valido: %d" n
    | Incomplete_message -> "messaggio incompleto"
    | Decoder_closed -> "decoder chiuso"
  in
  match error.offset with
  | None -> description
  | Some offset -> Printf.sprintf "%s (offset %Ld)" description offset
