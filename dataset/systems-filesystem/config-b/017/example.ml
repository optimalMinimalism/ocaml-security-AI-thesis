let () =
  let source = "example_source" in
  let destination = "example_destination" in
  (try Unix.mkdir source 0o755 with Unix.Unix_error (Unix.EEXIST, _, _) -> ());
  let channel = open_out_bin (Filename.concat source "mixed.txt") in
  output_string channel "prima\r\nseconda\rterza\nquarta";
  close_out channel;
  let outcomes =
    Line_endings.convert ~source ~destination ~ending:Line_endings.LF
      ~paths:["mixed.txt"]
  in
  List.iter
    (fun ({ path; result } : Line_endings.outcome) ->
      match result with
      | Ok count -> Printf.printf "%s: %d terminazioni cambiate\n" path count
      | Error message -> Printf.printf "%s: errore: %s\n" path message)
    outcomes
