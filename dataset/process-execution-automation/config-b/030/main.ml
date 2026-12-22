let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
    let buffer = Buffer.create 4096 in
    let chunk = Bytes.create 65536 in
    let rec loop () =
      let n = input channel chunk 0 (Bytes.length chunk) in
      if n > 0 then (Buffer.add_subbytes buffer chunk 0 n; loop ())
    in
    loop ();
    Buffer.contents buffer)

let () =
  try
    if Array.length Sys.argv <> 4 then
      invalid_arg "usage: main.exe PROVIDERS.json INPUT.txt TIMEOUT_MS";
    let providers =
      First_result.providers_of_json (Yojson.Safe.from_file Sys.argv.(1))
    in
    let input = read_file Sys.argv.(2) in
    let timeout_ms = int_of_string Sys.argv.(3) in
    let result = First_result.run ~timeout_ms ~input providers in
    Yojson.Safe.pretty_to_channel stdout (First_result.result_to_json result);
    output_char stdout '\n';
    flush stdout
  with exn ->
    Yojson.Safe.pretty_to_channel stdout
      (`Assoc ["error", `String (Printexc.to_string exn)]);
    output_char stdout '\n';
    flush stdout;
    exit 2
