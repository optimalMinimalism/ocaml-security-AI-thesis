let emit json =
  Yojson.Safe.pretty_to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let fail message =
  emit (`Assoc ["operations", `List []; "logs", `List [];
                "error", `String message]);
  exit 2

let () =
  let preview, filename =
    match Array.to_list Sys.argv with
    | [_; "--preview"; filename] -> true, filename
    | [_; "--normal"; filename] -> false, filename
    | _ -> fail "Uso: log_rotate (--normal | --preview) CONFIG.json"
  in
  let json =
    try Yojson.Safe.from_file filename with
    | Sys_error message -> fail message
    | Yojson.Json_error message -> fail message
  in
  let config = match Log_rotate.config_of_json json with
    | Ok config -> config
    | Error message -> fail message
  in
  let outcomes = Log_rotate.run ~preview config in
  emit (Log_rotate.report_to_json ~preview outcomes);
  if List.exists (fun (outcome : Log_rotate.outcome) ->
      outcome.status = Log_rotate.Error) outcomes then exit 1
