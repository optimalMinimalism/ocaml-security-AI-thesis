let () =
  if Array.length Sys.argv <> 2 then (
    prerr_endline "Usage: main.exe CONFIG.json";
    exit 2
  );
  try
    let config = Resource_queue.config_of_json (Yojson.Safe.from_file Sys.argv.(1)) in
    Resource_queue.run config
  with e ->
    prerr_endline ("resource-service: " ^ Printexc.to_string e);
    exit 1
