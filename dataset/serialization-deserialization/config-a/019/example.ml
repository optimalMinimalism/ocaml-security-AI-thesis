open Music_codec

let get = function
  | Ok value -> value
  | Error (Unrepresentable_sequence { position; reason })
  | Error (Incomplete_data { position; reason })
  | Error (Unrecognized_structure { position; reason }) ->
      failwith (Printf.sprintf "byte %d: %s" position reason)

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
  Printf.printf "Decoded %d events from %d bytes; %d trailing bytes remain.\n"
    (List.length decoded.events) consumed (Bytes.length input - 6 - consumed)
(* Run with: dune exec ./example.exe *)
