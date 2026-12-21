let () =
  if Array.length Sys.argv <> 2 then (prerr_endline "usage: main CONFIG.json"; exit 2);
  try
    let config = Yojson.Basic.from_file Sys.argv.(1) in
    Resource_queue.run (Resource_queue.config config)
  with ex -> prerr_endline (Printexc.to_string ex); exit 1
