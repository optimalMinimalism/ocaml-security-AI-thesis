let packet =
  (* ID 0x1234, RD, una domanda, nessun altro record. *)
  "\018\052\001\000\000\001\000\000\000\000\000\000"
  ^ "\007example\003org\000"
  ^ "\000\001\000\001"

let () =
  match Dns_questions.parse packet with
  | Error error ->
      Printf.eprintf "Errore DNS all'offset %d\n" error.offset;
      exit 1
  | Ok message ->
      List.iter
        (fun (question : Dns_questions.question) ->
          let name =
            match question.name with
            | [] -> "."
            | labels -> String.concat "." labels
          in
          Printf.printf "%s\n" name)
        message.questions;
      Printf.printf "Offset finale: %d\n" message.final_offset
