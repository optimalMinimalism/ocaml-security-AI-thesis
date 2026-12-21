let emit json =
  Yojson.Basic.to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let () =
  let summary = Common.empty_summary () in
  let report error =
    emit (`Assoc (("error", error) :: Common.summary_fields summary));
    exit 1
  in
  try
    if Array.length Sys.argv <> 5 then
      Common.fail ~operation:"arguments" ~path:""
        "Uso: scaffold MANIFEST DESTINAZIONE skip|overwrite VARIABILI_JSON";
    let manifest = Sys.argv.(1) in
    let destination = Sys.argv.(2) in
    let policy = match Sys.argv.(3) with
      | "skip" -> Writer.Skip
      | "overwrite" -> Writer.Overwrite
      | _ -> Common.fail ~operation:"arguments" ~path:Sys.argv.(3)
          "Politica richiesta: skip oppure overwrite"
    in
    let variables = Loader.variables Sys.argv.(4) in
    let template = Loader.load manifest in
    let plan = Expander.expand variables template in
    Writer.write ~destination ~policy ~summary plan;
    emit (`Assoc (Common.summary_fields summary))
  with
  | Expander.Missing_variables names ->
      report (`Assoc [
        "type", `String "missing_variables";
        "names", `List (List.map (fun name -> `String name) names)
      ])
  | Common.Error (operation, path, message) ->
      report (`Assoc [
        "type", `String "operation_failed";
        "operation", `String operation;
        "path", `String path;
        "message", `String message
      ])
  | exn ->
      report (`Assoc [
        "type", `String "unexpected_error";
        "operation", `String "execution";
        "message", `String (Printexc.to_string exn)
      ])
