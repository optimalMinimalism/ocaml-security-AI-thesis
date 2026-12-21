let () =
  let line = "@time=2026-12-21T12:00:00Z;example=hello\\sworld :alice!u@host PRIVMSG #ocaml :Ciao a tutti!\r\n" in
  match Irc_line.parse line with
  | Error e -> Printf.eprintf "Errore al byte %d: %s\n" e.position e.description
  | Ok m ->
      List.iter (fun (key, value) ->
        match value with
        | None -> Printf.printf "Tag: %s (senza valore)\n" key
        | Some v -> Printf.printf "Tag: %s=%s\n" key v) m.tags;
      Option.iter (Printf.printf "Prefisso: %s\n") m.prefix;
      (match m.command with
       | Irc_line.Named name -> Printf.printf "Comando: %s\n" name
       | Irc_line.Numeric n -> Printf.printf "Comando: %03d\n" n);
      List.iter (Printf.printf "Parametro: %s\n") m.params
