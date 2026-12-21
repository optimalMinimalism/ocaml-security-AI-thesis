let print_json json = print_endline (Yojson.Safe.to_string json)

let () =
  try
    let result = match Array.to_list Sys.argv with
      | [_; "split"; source; output_dir; size] ->
          let max_bytes = try Int64.of_string size with Failure _ -> raise (File_parts_lib.Error (size, "dimensione massima non valida")) in
          File_parts_lib.split ~source ~output_dir ~max_bytes
      | [_; "join"; index_path; output_path] ->
          File_parts_lib.join ~index_path ~output_path
      | _ -> raise (File_parts_lib.Error (Sys.argv.(0), "uso: file_parts split SORGENTE DIRECTORY DIMENSIONE_BYTE | file_parts join INDICE DESTINAZIONE"))
    in
    print_json (`Assoc ["part_count", `Int result.part_count; "total_bytes", `Intlit (Int64.to_string result.total_bytes)])
  with
  | File_parts_lib.Error (path, message) ->
      prerr_endline (Yojson.Safe.to_string (`Assoc ["error", `String message; "path", `String path]));
      exit 1
