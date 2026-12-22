let () =
  let line =
    "@account=mario;label=ciao\\sIRC;flag;empty= :mario!user@host PRIVMSG #ocaml :Ciao,  mondo!\r\n"
  in
  match Irc_line.parse line with
  | Error error ->
      Printf.eprintf "Errore al byte %d: %s\n"
        error.position error.description;
      exit 1
  | Ok message ->
      List.iter
        (fun (key, value) ->
          match value with
          | None -> Printf.printf "Tag %S: senza valore\n" key
          | Some value -> Printf.printf "Tag %S = %S\n" key value)
        message.tags;
      (match message.prefix with
       | None -> Printf.printf "Prefisso: assente\n"
       | Some prefix -> Printf.printf "Prefisso: %S\n" prefix);
      (match message.command with
       | Irc_line.Named name -> Printf.printf "Comando: %s\n" name
       | Irc_line.Numeric number -> Printf.printf "Risposta: %03d\n" number);
      List.iteri
        (fun i param -> Printf.printf "Parametro %d: %S\n" i param)
        message.params
