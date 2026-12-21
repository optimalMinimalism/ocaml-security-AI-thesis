let () =
  let prefix = if Array.length Sys.argv > 1 then Sys.argv.(1) else "" in
  try
    while true do
      let line = input_line stdin in
      print_endline (prefix ^ line)
    done
  with End_of_file -> ()
