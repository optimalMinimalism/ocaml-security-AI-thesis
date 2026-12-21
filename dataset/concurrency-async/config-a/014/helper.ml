let () =
  print_endline "first output line";
  prerr_endline "first error line";
  print_string "final output without newline";
  flush stdout;
  prerr_endline "second error line"
