let input =
  "INVITE sip:bob@example.com SIP/2.0\r\n"
  ^ "Via: SIP/2.0/UDP first.example.com;branch=z9hG4bK-one\r\n"
  ^ "v: SIP/2.0/TCP second.example.com;branch=z9hG4bK-two\r\n"
  ^ "Subject: Una chiamata\r\n"
  ^ "\t di esempio  \r\n"
  ^ "Content-Length: 0\r\n"
  ^ "\r\n"
  ^ "byte successivi\000\255"

let () =
  match Sip_headers.parse input with
  | Error error ->
      Printf.eprintf "Errore alla riga %d: %s\n"
        error.line error.description;
      exit 1
  | Ok message ->
      (match message.start_line with
       | Sip_headers.Request request ->
           Printf.printf "Richiesta: %s %s\n" request.method_ request.uri
       | Sip_headers.Response response ->
           Printf.printf "Risposta: %03d %s\n"
             response.status_code response.reason_phrase);
      List.iter
        (fun header ->
          Printf.printf "%s: %s\n" header.Sip_headers.name header.value)
        message.headers;
      let vias = Sip_headers.find_all message "V" in
      Printf.printf "Occorrenze Via: %d\n" (List.length vias);
      Printf.printf "Resto: %S\n" message.rest
