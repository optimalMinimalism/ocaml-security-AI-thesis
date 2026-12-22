let () =
  if Array.length Sys.argv <> 2 then begin
    Printf.eprintf "Uso: %s configurazione.json\n%!" Sys.argv.(0);
    exit 2
  end;
  try
    let config = Watcher.load_config Sys.argv.(1) in
    Watcher.run config
  with exn ->
    Printf.eprintf "dev_watch: %s\n%!" (Printexc.to_string exn);
    exit 1
