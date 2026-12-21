let () =
  Printf.printf "diagnostic_demo: ok\n";
  Printf.eprintf "pid=%d\n" (Unix.getpid ());
  flush stdout;
  flush stderr
