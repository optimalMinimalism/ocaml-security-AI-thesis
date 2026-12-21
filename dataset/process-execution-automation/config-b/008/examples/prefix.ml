let () =
  let prefix = if Array.length Sys.argv > 1 then Sys.argv.(1) else "> " in
  let rec loop () =
    match input_line stdin with
    | line -> output_string stdout prefix; output_string stdout line;
              output_char stdout '\n'; loop ()
    | exception End_of_file -> flush stdout
  in
  try loop () with exn ->
    prerr_endline (Printexc.to_string exn);
    exit 1
