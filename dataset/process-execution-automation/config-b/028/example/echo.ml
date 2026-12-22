let () =
  let prefix = if Array.length Sys.argv > 1 then Sys.argv.(1) else "" in
  let suffix = if Array.length Sys.argv > 2 then Sys.argv.(2) else "" in
  (try
     while true do
       let line = input_line stdin in
       Printf.printf "%s%s%s\n" prefix line suffix
     done
   with End_of_file -> ());
  prerr_endline "elaborazione completata"
