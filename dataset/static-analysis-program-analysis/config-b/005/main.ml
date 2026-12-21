let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Uso: main.exe documento.json";
    exit 2
  end;
  try
    let document = Yojson.Basic.from_file Sys.argv.(1) in
    let result = Effect_engine.run document in
    Yojson.Basic.pretty_to_channel stdout result;
    output_char stdout '\n'
  with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1
