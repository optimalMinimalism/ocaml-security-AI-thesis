let () =
  if Array.length Sys.argv < 2 then (
    prerr_endline "Usage: main.exe INPUT.json";
    exit 2
  );
  let input = Yojson.Basic.from_file Sys.argv.(1) in
  Loops.analyze input |> Yojson.Basic.pretty_to_channel stdout;
  print_newline ()
