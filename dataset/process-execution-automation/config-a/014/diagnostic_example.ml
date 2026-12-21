let () =
  Printf.printf "diagnostic: ok\n";
  Printf.eprintf "pid: %d\n" (Unix.getpid ())
