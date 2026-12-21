let () =
  try
    while true do
      let line = read_line () in
      print_endline (String.uppercase_ascii line)
    done
  with End_of_file -> ()
