let () =
  Printf.printf "Demo server started; edit watched.txt to restart me.\n%!";
  while true do
    Unix.sleep 2;
    Printf.printf "Demo server heartbeat\n%!"
  done
