(* Eseguire con: dune exec ./example.exe *)
let packet =
  "\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00"
  ^ "\x07example\x03org\x00\x00\x01\x00\x01"

let () =
  match Dns_questions.parse packet with
  | Ok message ->
      List.iter
        (fun (question : Dns_questions.question) ->
          print_endline (String.concat "." question.name))
        message.questions
  | Error error ->
      let reason =
        match error.reason with
        | Dns_questions.Incomplete_data -> "dati incompleti"
        | Dns_questions.Unsupported_label -> "etichetta non supportata"
        | Dns_questions.Cyclic_reference -> "riferimento ciclico"
      in
      Printf.eprintf "Errore all'offset %d: %s\n" error.offset reason;
      exit 1
