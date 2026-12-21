let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let report = Reaching_defs.analyze (Reaching_defs.program_of_json input) in
    Yojson.Basic.pretty_to_channel stdout (Reaching_defs.report_to_json report);
    output_char stdout '\n'
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1
