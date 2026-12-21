let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Uso: main.exe FILE.json";
    exit 2
  end;
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let output = Loops.analyze input in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n'
  with
  | Invalid_argument message
  | Sys_error message
  | Yojson.Json_error message ->
      prerr_endline ("Errore: " ^ message);
      exit 1
