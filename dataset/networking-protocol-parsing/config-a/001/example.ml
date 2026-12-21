let packet =
  "\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00\x07example\x03org\x00\x00\x01\x00\x01"

let describe_reason = function
  | Dns_questions.Incomplete_data { needed; available } ->
      Printf.sprintf "dati incompleti: richiesti %d byte, disponibili %d"
        needed available
  | Dns_questions.Unsupported_label first ->
      Printf.sprintf "prefisso di etichetta non supportato: 0x%02x" first
  | Dns_questions.Cyclic_reference -> "riferimento ciclico"

let () =
  match Dns_questions.parse packet with
  | Error error ->
      Printf.eprintf "Errore all'offset %d: %s\n"
        error.offset (describe_reason error.reason);
      exit 1
  | Ok message ->
      List.iter
        (fun (question : Dns_questions.question) ->
          let name =
            match question.name with
            | [] -> "."
            | labels -> String.concat "." labels
          in
          Printf.printf "%s (QTYPE=%d, QCLASS=%d)\n"
            name question.qtype question.qclass)
        message.questions;
      Printf.printf "Offset finale: %d\n" message.final_offset
