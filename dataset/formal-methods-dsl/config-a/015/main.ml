let () =
 if Array.length Sys.argv <> 4 then (prerr_endline "Uso: main WIDENING_DELAY NARROWING_STEPS FILE"; exit 2);
 try
  let widening_delay = int_of_string Sys.argv.(1) and narrowing_steps = int_of_string Sys.argv.(2) in
  let ic = open_in Sys.argv.(3) in
  let source = Fun.protect ~finally:(fun () -> close_in ic) (fun () -> really_input_string ic (in_channel_length ic)) in
  match Analyzer.analyze ~widening_delay ~narrowing_steps source with
  | Ok report -> print_endline (Yojson.Basic.pretty_to_string report)
  | Error message -> prerr_endline message; exit 1
 with Failure s | Sys_error s -> prerr_endline s; exit 1
