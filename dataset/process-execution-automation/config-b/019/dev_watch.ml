let () =
  if Array.length Sys.argv <> 2 then begin
    Printf.eprintf "Usage: %s CONFIG.json\n" Sys.argv.(0);
    exit 2
  end;
  try
    Watcher.run (Watcher.config_of_file Sys.argv.(1))
  with exn ->
    Printf.eprintf "dev_watch: %s\n%!" (Printexc.to_string exn);
    exit 1
