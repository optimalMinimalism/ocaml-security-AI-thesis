let () =
  if Array.length Sys.argv <> 3 then (prerr_endline "usage: demo_provider DELAY_MS LABEL"; exit 2);
  let delay = float_of_string Sys.argv.(1) /. 1000. in
  let b = Buffer.create 128 in
  (try while true do Buffer.add_channel b stdin 1 done with End_of_file -> ());
  Unix.sleepf delay;
  Printf.printf "%s: %s\n%!" Sys.argv.(2) (Buffer.contents b)
