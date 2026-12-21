let emit json = print_endline (Yojson.Basic.to_string json)
let fail operation message =
  emit (`Assoc ["error", `String message; "operation", `String operation;
    "created", `List []; "overwritten", `List []; "skipped", `List []; "directories_created", `List []]);
  exit 1
let () =
  if Array.length Sys.argv <> 5 then fail "arguments" "usage: scaffold MANIFEST DESTINATION skip|overwrite VARIABLES_JSON";
  let manifest_path = Sys.argv.(1) and destination = Sys.argv.(2) in
  let policy = match Sys.argv.(3) with "skip" -> Writer.Skip | "overwrite" -> Writer.Overwrite | _ -> fail "arguments" "policy must be skip or overwrite" in
  let protect operation f =
    try f () with
    | Sys_error message | Failure message | Yojson.Json_error message -> fail operation message
    | Unix.Unix_error (e, _, _) -> fail operation (Unix.error_message e)
  in
  let model = protect ("read manifest " ^ manifest_path) (fun () -> Model.load manifest_path) in
  let vars = protect ("read variables " ^ Sys.argv.(4)) (fun () -> Model.variables Sys.argv.(4)) in
  let prepared = protect "read and expand model" (fun () -> Expand.prepare ~manifest_path model vars) in
  match prepared with
  | Error names -> emit (`Assoc ["error", `String "missing variables"; "missing", `List (List.map (fun s -> `String s) names)]); exit 1
  | Ok prepared -> match Writer.run ~destination policy prepared with
    | Ok result -> emit result
    | Error error -> emit error; exit 1
