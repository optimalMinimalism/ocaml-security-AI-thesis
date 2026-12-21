let () =
  let suffix = if Array.length Sys.argv > 1 then Sys.argv.(1) else "" in
  try
    while true do
      let line = read_line () in
      print_endline (line ^ suffix)
    done
  with End_of_file -> ()
