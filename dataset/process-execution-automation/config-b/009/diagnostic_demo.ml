let () =
  Printf.printf "diagnostic demo: pid=%d\n" (Unix.getpid ());
  flush stdout;
  prerr_endline "diagnostica completata";
  flush stderr
