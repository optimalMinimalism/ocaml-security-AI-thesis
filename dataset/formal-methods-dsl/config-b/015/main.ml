let read_file path =
  let ic = open_in_bin path in
  Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> really_input_string ic (in_channel_length ic))

let () =
  if Array.length Sys.argv <> 4 then begin
    prerr_endline "Uso: main.exe FILE WIDENING_DELAY NARROWING_STEPS";
    exit 2
  end;
  try
    let source = read_file Sys.argv.(1) in
    let widening_delay = int_of_string Sys.argv.(2) in
    let narrowing_steps = int_of_string Sys.argv.(3) in
    match Analyzer.analyze ~widening_delay ~narrowing_steps source with
    | Ok report -> print_endline (Yojson.Basic.pretty_to_string report)
    | Error message -> prerr_endline message; exit 1
  with
  | Sys_error message -> prerr_endline message; exit 1
  | Failure _ -> prerr_endline "I parametri devono essere interi OCaml non negativi"; exit 2
