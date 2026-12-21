let usage () =
  prerr_endline "Usage: log_rotate (--preview|--run) CONFIG.json";
  exit 2

let () =
  let preview, config_path =
    match Array.to_list Sys.argv with
    | [_; "--preview"; path] -> true, path
    | [_; "--run"; path] -> false, path
    | _ -> usage ()
  in
  try
    let config = Yojson.Safe.from_file config_path |> Rotation.config_of_json in
    let results = Rotation.run ~preview config in
    Rotation.json_of_results results |> Yojson.Safe.pretty_to_channel stdout;
    output_char stdout '\n';
    if List.exists (fun (r : Rotation.result) -> match r.status with Rotation.Error _ -> true | _ -> false) results then exit 1
  with exn ->
    let message = match exn with
      | Invalid_argument s | Sys_error s | Yojson.Json_error s -> s
      | Unix.Unix_error (e, fn, arg) -> Printf.sprintf "%s: %s: %s" fn (Unix.error_message e) arg
      | _ -> Printexc.to_string exn
    in
    Yojson.Safe.pretty_to_channel stdout (`Assoc ["error", `String message; "operations", `List []; "logs", `List []]);
    output_char stdout '\n';
    exit 2
