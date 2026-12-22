let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel) (fun () ->
    let buffer = Buffer.create 4096 in
    let bytes = Bytes.create 16384 in
    let rec loop () =
      let count = input channel bytes 0 (Bytes.length bytes) in
      if count <> 0 then (Buffer.add_subbytes buffer bytes 0 count; loop ())
    in
    loop ();
    Buffer.contents buffer)

let () =
  try
    if Array.length Sys.argv <> 4 then
      invalid_arg "usage: main.exe providers.json input.txt timeout_ms";
    let providers = First_result.providers_of_json (Yojson.Safe.from_file Sys.argv.(1)) in
    let text = read_file Sys.argv.(2) in
    let timeout_ms = int_of_string Sys.argv.(3) in
    let result = First_result.run ~timeout_ms ~input:text providers in
    Yojson.Safe.pretty_to_channel stdout (First_result.to_json result);
    print_newline ()
  with exn ->
    Yojson.Safe.pretty_to_channel stdout
      (`Assoc ["error", `String (Printexc.to_string exn)]);
    print_newline ();
    exit 2
