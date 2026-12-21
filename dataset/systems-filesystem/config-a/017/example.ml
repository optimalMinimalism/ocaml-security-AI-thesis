let () =
  let source = "example_source" in
  let destination = "example_output" in
  (try Unix.mkdir source 0o755 with Unix.Unix_error (Unix.EEXIST, _, _) -> ());
  let channel = open_out_bin (Filename.concat source "mixed.txt") in
  output_string channel "prima\r\nseconda\rterza\nultima";
  close_out channel;
  let outcomes =
    Line_endings.convert ~source ~destination ~ending:Line_endings.LF
      ~paths:["mixed.txt"]
  in
  List.iter (fun (outcome : Line_endings.outcome) ->
    match outcome.result with
    | Ok count -> Printf.printf "%s: %d terminazioni cambiate\n" outcome.path count
    | Error message -> Printf.eprintf "%s: %s\n" outcome.path message
  ) outcomes
