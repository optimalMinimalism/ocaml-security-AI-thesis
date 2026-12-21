let () =
  (* CON, GET, identificatore 0x1234, nessun token.
     Uri-Path (11) = "sensors"; Uri-Path (11) = "temp";
     marcatore e payload testuale. *)
  let datagram = "\x40\x01\x12\x34\xB7sensors\x04temp\xFF22.5 C" in
  match Coap_datagram.parse datagram with
  | Error error ->
      Printf.eprintf "Datagramma non valido al byte %d\n" error.offset;
      exit 1
  | Ok message ->
      Printf.printf "Versione=%d tipo=%d codice=%d id=%d token=%S\n"
        message.version message.typ message.code message.message_id message.token;
      List.iter
        (fun (option : Coap_datagram.coap_option) ->
          Printf.printf "Opzione %d: %S\n" option.number option.value)
        message.options;
      match message.payload with
      | None -> print_endline "Nessun payload"
      | Some payload -> Printf.printf "Payload: %s\n" payload
