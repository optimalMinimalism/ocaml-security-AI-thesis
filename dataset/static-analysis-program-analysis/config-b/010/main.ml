let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Usage: main.exe INPUT.json";
    exit 2
  end;
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let output = Effect_engine.run input in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n'
  with
  | Sys_error message | Yojson.Json_error message | Invalid_argument message ->
      prerr_endline message;
      exit 1
  | Yojson.Basic.Util.Type_error (message, _) ->
      prerr_endline message;
      exit 1
  | Not_found ->
      prerr_endline "Input contains an unknown reference";
      exit 1
