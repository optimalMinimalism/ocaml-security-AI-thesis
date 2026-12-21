let () =
  print_endline "preparation complete";
  if Sys.file_exists "reject" then (prerr_endline "candidate rejected"; exit 1)
