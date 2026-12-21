let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let program = Protocol_analysis.program_of_json input in
    let report = Protocol_analysis.analyze program in
    Yojson.Basic.pretty_to_channel stdout report;
    output_char stdout '\n'
  with
  | Invalid_argument message | Failure message -> prerr_endline message; exit 1
  | Yojson.Json_error message -> prerr_endline message; exit 1
