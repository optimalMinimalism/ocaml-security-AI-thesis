let emit channel json =
  output_string channel (Yojson.Safe.to_string json);
  output_char channel '\n';
  flush channel

let error path message code =
  emit stderr (`Assoc ["error", `String message; "path", `String path]);
  exit code

let () =
  let context = ref "." in
  try
    let summary = match Array.to_list Sys.argv with
      | [_; "split"; source; output_dir; maximum] ->
          context := source;
          let max_bytes =
            try Int64.of_string maximum with Failure _ ->
              raise (File_parts_lib.Error
                (output_dir, "dimensione massima non valida: " ^ maximum))
          in
          File_parts_lib.split ~source ~output_dir ~max_bytes
      | [_; "join"; index_path; output] ->
          context := index_path;
          File_parts_lib.join ~index_path ~output
      | _ ->
          error "."
            "uso: file_parts split SORGENTE DIRECTORY MAX_BYTES | file_parts join INDICE DESTINAZIONE"
            2
    in
    emit stdout (File_parts_lib.summary_to_json summary)
  with
  | File_parts_lib.Error (path, message) -> error path message 1
  | Unix.Unix_error (e, operation, path) ->
      error (if path = "" then !context else path)
        (operation ^ ": " ^ Unix.error_message e) 1
  | Sys_error message -> error !context message 1
