let print_json channel json =
  Yojson.Safe.to_channel channel json;
  output_char channel '\n';
  flush channel

let usage () =
  prerr_endline "Usage: file_parts split SOURCE OUTPUT_DIR MAX_BYTES | file_parts join INDEX_JSON OUTPUT_FILE";
  exit 2

let () =
  try
    let result = match Array.to_list Sys.argv with
      | [_; "split"; source; output_dir; size] ->
          let max_size = try Int64.of_string size with Failure _ ->
            raise (File_parts_lib.Error (source, "invalid maximum part size")) in
          File_parts_lib.split ~source ~output_dir ~max_size
      | [_; "join"; index_path; output_path] ->
          File_parts_lib.join ~index_path ~output_path
      | _ -> usage ()
    in
    print_json stdout (`Assoc [
      ("part_count", `Int result.part_count);
      ("total_bytes", `Intlit (Int64.to_string result.total_bytes))
    ])
  with
  | File_parts_lib.Error (path, message) ->
      print_json stderr (`Assoc [("error", `String message); ("path", `String path)]);
      exit 1
