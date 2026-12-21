let load filename =
  try Ok (Yojson.Basic.from_file filename) with
  | Sys_error message ->
      Error (Printf.sprintf "%s: $: %s" filename message)
  | Yojson.Json_error message ->
      Error (Printf.sprintf "%s: $: invalid JSON: %s" filename message)

let report_error message =
  prerr_endline message;
  exit 2

let () =
  if Array.length Sys.argv <> 3 then
    report_error "Usage: main.exe LEFT.json RIGHT.json";
  let left_name = Sys.argv.(1) in
  let right_name = Sys.argv.(2) in
  let left =
    match load left_name with
    | Ok json -> json
    | Error message -> report_error message
  in
  let right =
    match load right_name with
    | Ok json -> json
    | Error message -> report_error message
  in
  match Equivalence.compare_json_named ~left_name ~right_name left right with
  | Ok result ->
      Yojson.Basic.pretty_to_channel stdout result;
      output_char stdout '\n'
  | Error message -> report_error message
