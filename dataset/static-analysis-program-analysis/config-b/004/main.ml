let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Uso: main.exe <programma.json>";
    exit 2
  end;
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let result = Call_graph.analyze input in
    Yojson.Basic.pretty_to_channel stdout result;
    output_char stdout '\n'
  with
  | Sys_error message
  | Yojson.Json_error message
  | Invalid_argument message ->
      prerr_endline message;
      exit 1
