open Rotation.Log_rotation

let emit json =
  Yojson.Safe.pretty_to_channel stdout json;
  output_char stdout '\n';
  flush stdout

let fatal message =
  emit (`Assoc ["operations", `List []; "logs", `List [];
                "error", `String message]);
  exit 2

let () =
  let preview, filename = match Array.to_list Sys.argv with
    | [_; "--preview"; filename] -> true, filename
    | [_; "--normal"; filename] -> false, filename
    | _ -> fatal "Uso: log_rotate (--normal | --preview) CONFIG.json"
  in
  let json =
    try Yojson.Safe.from_file filename with
    | Sys_error message -> fatal message
    | Yojson.Json_error message -> fatal message
  in
  let config = match config_of_json json with
    | Ok config -> config
    | Error message -> fatal message
  in
  let report = run ~preview config in
  emit report;
  let has_errors = match report with
    | `Assoc fields ->
        (match List.assoc_opt "logs" fields with
         | Some (`List logs) -> List.exists (function
             | `Assoc fields ->
                 List.assoc_opt "status" fields = Some (`String "error")
             | _ -> false) logs
         | _ -> false)
    | _ -> false
  in
  if has_errors then exit 1
