let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Usage: main.exe PROGRAM.json";
    exit 2
  end;
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let output = Liveness.analyze input in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n'
  with
  | Sys_error message | Invalid_argument message ->
      prerr_endline message;
      exit 1
  | Yojson.Json_error message ->
      prerr_endline message;
      exit 1
  | Not_found ->
      prerr_endline "Unknown successor block";
      exit 1
