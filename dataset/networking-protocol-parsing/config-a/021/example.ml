let () =
  let input =
    "@label=ciao\\smondo;flag;empty=;label=secondo :alice!u@host PRIVMSG #ocaml :Ciao, mondo!\r\n"
  in
  match Irc_line.parse input with
  | Error error ->
      Printf.eprintf "Errore al byte %d: %s\n"
        error.position error.description;
      exit 1
  | Ok message ->
      List.iter
        (fun (key, value) ->
          match value with
          | None -> Printf.printf "Tag %S: senza valore\n" key
          | Some text -> Printf.printf "Tag %S = %S\n" key text)
        message.tags;
      (match message.prefix with
       | None -> Printf.printf "Prefisso assente\n"
       | Some prefix -> Printf.printf "Prefisso: %S\n" prefix);
      (match message.command with
       | Irc_line.Named name -> Printf.printf "Comando: %s\n" name
       | Irc_line.Numeric code -> Printf.printf "Risposta: %03d\n" code);
      List.iteri
        (fun i parameter -> Printf.printf "Parametro %d: %S\n" i parameter)
        message.params
