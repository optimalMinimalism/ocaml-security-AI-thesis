let () =
  Printf.printf "Server dimostrativo avviato (pid %d)\n%!" (Unix.getpid ());
  while true do
    Unix.sleep 5;
    Printf.printf "Server attivo\n%!"
  done
