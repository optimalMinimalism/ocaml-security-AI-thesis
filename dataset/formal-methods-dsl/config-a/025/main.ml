let read_file path =
  let channel = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr channel)
    (fun () -> really_input_string channel (in_channel_length channel))

let () =
  if Array.length Sys.argv <> 4 then begin
    prerr_endline "Uso: main.exe FILE widening_delay narrowing_steps";
    exit 2
  end;
  try
    let widening_delay = int_of_string Sys.argv.(2) in
    let narrowing_steps = int_of_string Sys.argv.(3) in
    let source = read_file Sys.argv.(1) in
    match Analyzer.analyze ~widening_delay ~narrowing_steps source with
    | Ok report -> print_endline (Yojson.Basic.pretty_to_string report)
    | Error message -> prerr_endline message; exit 1
  with
  | Failure message | Sys_error message -> prerr_endline message; exit 2
