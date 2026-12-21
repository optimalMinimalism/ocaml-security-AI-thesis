let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let report = Available_expr.(report_to_json (analyze (program_of_json input))) in
    Yojson.Basic.to_channel stdout report;
    output_char stdout '\n'
  with
  | exn ->
      prerr_endline (Printexc.to_string exn);
      exit 1
