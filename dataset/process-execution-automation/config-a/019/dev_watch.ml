let () =
  if Array.length Sys.argv <> 2 then begin
    Printf.eprintf "Uso: %s configurazione.json\n" Sys.argv.(0);
    exit 2
  end;
  try Watcher.run (Watcher.load_config Sys.argv.(1)) with exn ->
    Printf.eprintf "Errore: %s\n" (Printexc.to_string exn);
    exit 1
