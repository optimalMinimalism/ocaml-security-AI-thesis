let () =
  let b = Buffer.create 128 in
  (try while true do Buffer.add_channel b stdin 1 done with End_of_file -> ());
  Printf.printf "Fast: %s%!" (Buffer.contents b)
