let () =
  try
    let document = Yojson.Basic.from_channel stdin in
    let result = Coverage.analyze document in
    Yojson.Basic.pretty_to_channel stdout result;
    output_char stdout '\n';
    flush stdout
  with
  | Yojson.Json_error message
  | Invalid_argument message ->
      prerr_endline ("Errore: " ^ message);
      exit 1
  | Yojson.Basic.Util.Type_error (message, _) ->
      prerr_endline ("Errore JSON: " ^ message);
      exit 1
