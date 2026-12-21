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
  with
  | Sys_error message
  | Yojson.Json_error message
  | Invalid_argument message ->
      prerr_endline message;
      exit 1
  | Yojson.Basic.Util.Type_error (message, _) ->
      prerr_endline ("Formato JSON non valido: " ^ message);
      exit 1
  | Not_found ->
      prerr_endline "Riferimento a un nome o blocco inesistente";
      exit 1
