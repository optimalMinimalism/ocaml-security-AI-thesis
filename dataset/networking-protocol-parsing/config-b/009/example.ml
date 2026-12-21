let () =
  (* CoAP v1, CON, GET, message ID 0x1234; Uri-Path: sensors/temp. *)
  let datagram = "\x40\x01\x12\x34\xB7sensors\x04temp\xFFhello" in
  match Coap_datagram.parse datagram with
  | Error e -> Printf.eprintf "Errore CoAP all'offset %d\n" e.offset; exit 1
  | Ok message ->
      Printf.printf "versione=%d tipo=%d codice=%d id=%d\n"
        message.version message.message_type message.code message.message_id;
      List.iter
        (fun (option : Coap_datagram.option_field) ->
          Printf.printf "opzione %d: %S\n" option.number option.value)
        message.options;
      match message.payload with
      | None -> print_endline "nessun payload"
      | Some payload -> Printf.printf "payload: %s\n" payload
