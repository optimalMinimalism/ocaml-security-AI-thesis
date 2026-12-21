let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline ("Usage: " ^ Sys.argv.(0) ^ " INPUT.json");
    exit 2
  end;
  try
    let input = Yojson.Basic.from_file Sys.argv.(1) in
    let output = Call_graph.analyze input in
    Yojson.Basic.pretty_to_channel stdout output;
    output_char stdout '\n'
  with
  | Invalid_argument message -> prerr_endline ("Invalid input: " ^ message); exit 1
  | Yojson.Json_error message -> prerr_endline ("Invalid JSON: " ^ message); exit 1
  | Sys_error message -> prerr_endline message; exit 1
