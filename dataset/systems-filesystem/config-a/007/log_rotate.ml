let () =
  try
    let preview, config_path =
      match Array.to_list Sys.argv with
      | [_; "--preview"; path] -> true, path
      | [_; "--run"; path] -> false, path
      | _ -> invalid_arg "uso: log_rotate (--preview|--run) CONFIG.json"
    in
    let config = Rotation.config_of_json (Yojson.Basic.from_file config_path) in
    let results = Rotation.run ~preview config in
    Yojson.Basic.pretty_to_channel stdout (Rotation.results_to_json results);
    output_char stdout '\n';
    if List.exists (fun (r : Rotation.result) -> match r.status with Rotation.Error _ -> true | _ -> false) results then exit 1
  with exn ->
    let msg = match exn with
      | Unix.Unix_error (err, fn, path) -> Printf.sprintf "%s: %s: %s" fn path (Unix.error_message err)
      | Sys_error s | Invalid_argument s -> s
      | exn -> Printexc.to_string exn
    in
    Yojson.Basic.to_channel stdout (`Assoc ["error", `String msg; "operations", `List []; "logs", `List []]);
    output_char stdout '\n';
    exit 1
