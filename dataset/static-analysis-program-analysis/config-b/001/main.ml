let () =
  if Array.length Sys.argv <> 2 then begin
    Printf.eprintf "Uso: %s <programma.json>\n" Sys.argv.(0);
    exit 2
  end;
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let output = Liveness.analyze input in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n';
    flush stdout
  with
  | Sys_error message
  | Yojson.Json_error message
  | Invalid_argument message ->
      Printf.eprintf "Errore: %s\n" message;
      exit 1
