let usage () =
  prerr_endline "Usage: disk_report ROOT K [EXCLUDED_DIRECTORY_NAME ...]";
  exit 2

let () =
  if Array.length Sys.argv < 3 then usage ();
  let k = match int_of_string_opt Sys.argv.(2) with
    | Some n when n >= 0 -> n
    | _ -> usage ()
  in
  let rec excluded i acc =
    if i = Array.length Sys.argv then List.rev acc
    else excluded (i + 1) (Sys.argv.(i) :: acc)
  in
  let report = Disk_analysis.analyze ~root:Sys.argv.(1) ~k ~exclude:(excluded 3 []) in
  Yojson.Safe.to_channel stdout (Disk_analysis.to_json report);
  output_char stdout '\n'
