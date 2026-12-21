open Music_codec

let describe_error = function
  | Unrepresentable_sequence { position; reason } ->
      Printf.sprintf "unrepresentable at byte %d: %s" position reason
  | Incomplete_data { position; reason } ->
      Printf.sprintf "incomplete at byte %d: %s" position reason
  | Unrecognized_structure { position; reason } ->
      Printf.sprintf "unrecognized at byte %d: %s" position reason

let get = function
  | Ok value -> value
  | Error error -> failwith (describe_error error)

let () =
  let sequence = {
    ticks_per_quarter = 480;
    events = [
      { time = 0L; data = Tempo { microseconds_per_quarter = 500_000L } };
      { time = 0L; data = Note_on { channel = 0; note = 60; velocity = 100 } };
      { time = 480L; data = Note_off { channel = 0; note = 60 } };
    ];
  } in
  let encoded = get (encode sequence) in
  let input = Bytes.cat (Bytes.of_string "prefix") (Bytes.cat encoded (Bytes.of_string "suffix")) in
  let decoded, consumed = get (decode input ~offset:6) in
  assert (decoded = sequence);
  assert (consumed = Bytes.length encoded);
  Printf.printf "Decoded %d events; consumed %d bytes; remaining: %s\n"
    (List.length decoded.events) consumed
    (Bytes.sub_string input (6 + consumed) (Bytes.length input - 6 - consumed))
