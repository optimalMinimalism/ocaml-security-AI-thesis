let () =
  print_endline "first stdout line";
  flush stdout;
  prerr_endline "first stderr line";
  flush stderr;
  Unix.sleepf 0.1;
  print_string "final stdout fragment";
  flush stdout;
  prerr_endline "second stderr line";
  flush stderr
