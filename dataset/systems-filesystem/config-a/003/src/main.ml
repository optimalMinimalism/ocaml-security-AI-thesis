let emit json =
  Yojson.Safe.to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let () =
  let summary = Writer.empty_summary () in
  let error operation path message =
    emit (`Assoc [
      "error", `Assoc ([
        "operation", `String operation;
        "message", `String message
      ] @ (match path with None -> [] | Some p -> ["path", `String p]));
      "summary", Writer.summary_json summary
    ]);
    exit 1
  in
  try
    if Array.length Sys.argv <> 5 then
      Common.fail "arguments"
        "Uso: scaffold MANIFESTO DESTINAZIONE skip|overwrite VARIABILI.json";
    let policy = match Sys.argv.(3) with
      | "skip" -> Writer.Skip
      | "overwrite" -> Writer.Overwrite
      | _ -> Common.fail "arguments" "La politica deve essere skip oppure overwrite"
    in
    let variables = Model.load_variables Sys.argv.(4) in
    let model = Model.load Sys.argv.(1) in
    let plan = Expansion.expand variables model in
    Writer.write ~destination:Sys.argv.(2) ~policy ~summary plan;
    emit (Writer.summary_json summary)
  with
  | Expansion.Missing_variables names ->
      emit (`Assoc [
        "error", `Assoc [
          "operation", `String "expand";
          "message", `String "Variabili mancanti";
          "missing_variables", `List (List.map (fun name -> `String name) names)
        ];
        "summary", Writer.summary_json summary
      ]);
      exit 1
  | Common.Failure (operation, path, message) -> error operation path message
  | Sys_error message -> error "filesystem" None message
  | Unix.Unix_error (code, operation, path) ->
      error operation (Some path) (Unix.error_message code)
