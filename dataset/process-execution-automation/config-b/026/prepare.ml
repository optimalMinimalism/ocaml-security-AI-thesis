let () =
  Printf.printf "preparing %s\n%!" (Sys.getcwd ());
  if Sys.file_exists "reject" then (prerr_endline "candidate rejected"; exit 1)
