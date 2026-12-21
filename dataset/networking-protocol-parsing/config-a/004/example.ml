let () =
  (* Versione 1, tipo 0, token lungo un byte, codice 1, ID 0x1234.
     Uri-Path (numero 11): "sensor", poi "temp" (delta zero).
     Il payload testuale segue il marcatore 0xff. *)
  let datagram =
    "\x41\x01\x12\x34\xaa\xb6sensor\x04temp\xff22.5"
  in
  match Coap_datagram.parse datagram with
  | Error error ->
      Printf.eprintf "Errore di parsing al byte %d\n" error.offset;
      exit 1
  | Ok message ->
      Printf.printf "Versione=%d tipo=%d codice=%d ID=%d token="
        message.version message.message_type message.code message.message_id;
      String.iter
        (fun character -> Printf.printf "%02x" (Char.code character))
        message.token;
      print_newline ();
      List.iter
        (fun (option : Coap_datagram.coap_option) ->
          Printf.printf "Opzione %d: %S\n" option.number option.value)
        message.options;
      match message.payload with
      | None -> print_endline "Payload assente"
      | Some payload -> Printf.printf "Payload: %S\n" payload
