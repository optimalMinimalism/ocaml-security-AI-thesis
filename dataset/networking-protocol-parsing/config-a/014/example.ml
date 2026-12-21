(* Eseguire con: dune exec ./example.exe *)
let () =
  let input =
    "INVITE sip:bob@example.com SIP/2.0\r\n" ^
    "Via: SIP/2.0/UDP first.example.com\r\n" ^
    "v: SIP/2.0/TCP second.example.com\r\n" ^
    "Subject: chiamata\r\n" ^
    "\timportante\r\n" ^
    "\r\n" ^
    "corpo"
  in
  match Sip_headers.parse input with
  | Error e -> Printf.eprintf "Riga %d: %s\n" e.line e.description
  | Ok message ->
      List.iter (Printf.printf "Via: %s\n") (Sip_headers.find_all message "v");
      List.iter (Printf.printf "Subject: %s\n") (Sip_headers.find_all message "subject");
      Printf.printf "Resto: %s\n" message.remainder
