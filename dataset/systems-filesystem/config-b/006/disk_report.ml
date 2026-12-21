let usage () =
  prerr_endline "Usage: disk_report ROOT K [EXCLUDED_DIRECTORY_NAME ...]";
  exit 2

let () =
  if Array.length Sys.argv < 3 then usage ();
  let root = Sys.argv.(1) in
  let k = match int_of_string_opt Sys.argv.(2) with
    | Some n when n >= 0 -> n
    | _ -> usage ()
  in
  let excluded_names =
    Array.to_list (Array.sub Sys.argv 3 (Array.length Sys.argv - 3))
  in
  let report = Analyzer.analyze ~root ~k ~excluded_names in
  Yojson.Safe.to_channel stdout (Analyzer.to_json report);
  output_char stdout '\n'
