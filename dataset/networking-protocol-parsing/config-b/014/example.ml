let input =
  "INVITE sip:bob@example.com SIP/2.0\r\n\
   Via: SIP/2.0/UDP first.example.com\r\n\
   v: SIP/2.0/TCP second.example.com\r\n\
   Subject: una chiamata\r\n\
   \tcon continuazione\r\n\
   Content-Length: 4\r\n\
   \r\n\
   body"

let () =
  match Sip_headers.parse input with
  | Error e -> Printf.eprintf "Riga %d: %s\n" e.line e.description; exit 1
  | Ok message ->
      (match message.start_line with
       | Sip_headers.Request { meth; uri } -> Printf.printf "%s %s\n" meth uri
       | Sip_headers.Response { status_code; reason } -> Printf.printf "%03d %s\n" status_code reason);
      List.iter (Printf.printf "Via: %s\n") (Sip_headers.find_all message "v");
      List.iter (Printf.printf "Subject: %s\n") (Sip_headers.find_all message "subject");
      Printf.printf "Resto: %s\n" message.rest
