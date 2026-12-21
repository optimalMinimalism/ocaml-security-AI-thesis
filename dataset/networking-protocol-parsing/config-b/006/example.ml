let packet =
  "\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00" ^
  "\x07example\x03org\x00\x00\x01\x00\x01"

let () =
  match Dns_questions.parse packet with
  | Ok message ->
      List.iter
        (fun (question : Dns_questions.question) ->
          let name = match question.name with
            | [] -> "."
            | labels -> String.concat "." labels
          in
          Printf.printf "%s\n" name)
        message.questions
  | Error error ->
      let reason = match error.reason with
        | Dns_questions.Incomplete what -> "incomplete: " ^ what
        | Dns_questions.Unsupported_label byte ->
            Printf.sprintf "unsupported label prefix: 0x%02x" byte
        | Dns_questions.Compression_cycle -> "compression cycle"
      in
      Printf.eprintf "Error at offset %d: %s\n" error.offset reason;
      exit 1
