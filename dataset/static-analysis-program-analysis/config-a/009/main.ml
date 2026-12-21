let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Usage: main.exe INPUT.json";
    exit 2
  end;
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let output = Call_graph.analyze input in
    Yojson.Basic.pretty_to_channel stdout output;
    print_newline ()
  with
  | Sys_error message | Invalid_argument message | Yojson.Json_error message ->
      prerr_endline message;
      exit 1
