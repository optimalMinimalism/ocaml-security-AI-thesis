let () =
  try
    let input = Yojson.Basic.from_channel stdin in
    let document = Dimensions.document_of_json input in
    let report = Dimensions.analyze document in
    Yojson.Basic.to_channel stdout (Dimensions.json_of_report report);
    output_char stdout '\n'
  with
  | Invalid_argument message | Yojson.Json_error message ->
      prerr_endline message;
      exit 1
