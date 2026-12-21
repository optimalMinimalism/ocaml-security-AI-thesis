let () =
  (* CoAP GET, message ID 0x1234, Uri-Path: sensors/temp, payload: hello. *)
  let datagram = "\x40\x01\x12\x34\xb7sensors\x04temp\xffhello" in
  match Coap_datagram.parse datagram with
  | Error error ->
      Printf.eprintf "Errore al byte %d\n" error.offset;
      exit 1
  | Ok message ->
      Printf.printf "Versione: %d; tipo: %d; codice: %d; ID: %d\n"
        message.version message.message_type message.code message.message_id;
      List.iter
        (fun (option : Coap_datagram.option_value) ->
          Printf.printf "Opzione %d: %s\n" option.number option.value)
        message.options;
      match message.payload with
      | None -> print_endline "Nessun payload"
      | Some payload -> Printf.printf "Payload: %s\n" payload
