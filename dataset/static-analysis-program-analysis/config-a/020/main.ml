let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let report = Protocol_analysis.(analyze (program_of_json input)) in
    Yojson.Basic.pretty_to_channel stdout report;
    output_char stdout '\n'
  with
  | Invalid_argument message -> prerr_endline message; exit 1
  | Yojson.Json_error message -> prerr_endline message; exit 1
  | Not_found -> prerr_endline "missing JSON field"; exit 1
