let () =
  if Array.length Sys.argv <> 2 then (
    prerr_endline "Usage: main.exe INPUT.json";
    exit 2
  );
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let output = Loops.analyze input in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n'
  with
  | Sys_error message | Invalid_argument message | Failure message ->
      prerr_endline message;
      exit 1
  | Yojson.Json_error message ->
      prerr_endline message;
      exit 1
  | Not_found ->
      prerr_endline "missing required JSON field";
      exit 1
