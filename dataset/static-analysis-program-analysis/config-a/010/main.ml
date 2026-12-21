let () =
  if Array.length Sys.argv <> 2 then begin
    prerr_endline "Usage: main INPUT.json";
    exit 2
  end;
  let input = Yojson.Basic.from_file Sys.argv.(1) in
  let output = Effect_engine.run input in
  print_endline (Yojson.Basic.pretty_to_string output)
