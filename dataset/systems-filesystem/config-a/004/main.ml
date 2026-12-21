let usage =
  "uso: file_parts split SOURCE OUTPUT_DIR MAX_BYTES | file_parts join INDEX_JSON DESTINATION"

let decimal_size path text =
  if text = "" || not (String.for_all (fun c -> c >= '0' && c <= '9') text) then
    raise (File_parts.Error (path, "MAX_BYTES deve essere un intero decimale positivo"));
  let value = try Int64.of_string text with Failure _ ->
    raise (File_parts.Error (path, "MAX_BYTES fuori dall'intervallo int64")) in
  if value <= 0L then
    raise (File_parts.Error (path, "MAX_BYTES deve essere positivo"));
  value

let () =
  try
    let summary = match Array.to_list Sys.argv with
      | [_; "split"; source; output_dir; maximum] ->
          let max_bytes = decimal_size source maximum in
          File_parts.split ~source ~output_dir ~max_bytes
      | [_; "join"; index_path; destination] ->
          File_parts.join ~index_path ~destination
      | _ -> raise (File_parts.Error ("argv", usage))
    in
    Yojson.Safe.to_channel stdout (File_parts.summary_json summary);
    output_char stdout '\n';
    flush stdout
  with
  | File_parts.Error (path, message) ->
      Yojson.Safe.to_channel stderr
        (`Assoc ["error", `String message; "path", `String path]);
      output_char stderr '\n';
      flush stderr;
      exit 1
