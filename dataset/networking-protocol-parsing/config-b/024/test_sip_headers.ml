let parse text =
  match Sip_headers.parse text with
  | Ok message -> message
  | Error error ->
      failwith (Printf.sprintf "Riga %d: %s" error.line error.description)

let expect_error line text =
  match Sip_headers.parse text with
  | Error error -> assert (error.line = line)
  | Ok _ -> failwith "Errore atteso"

let () =
  let message = parse
    ("INVITE sip:a@example.org SIP/2.0\r\n" ^
     "V: first, second \t\r\n\t continued \t\r\n" ^
     "Via: third\r\nContent-Length: 0\r\n\r\n\000\255\n")
  in
  assert (Sip_headers.find_all message "VIA" = ["first, second continued"; "third"]);
  assert (message.rest = "\000\255\n");
  assert (List.map fst message.headers = ["via"; "via"; "content-length"]);
  let aliases = parse
    "OPTIONS sip:x SIP/2.0\r\nf: a\r\nt: b\r\ni: c\r\nm: d\r\nl: 0\r\nc: text/plain\r\n\r\n"
  in
  assert (List.map fst aliases.headers =
    ["from"; "to"; "call-id"; "contact"; "content-length"; "content-type"]);
  List.iter (fun wire ->
    match (parse wire).start_line with
    | Sip_headers.Response response ->
        assert (response.status_code = 200);
        assert (response.reason_phrase = "")
    | _ -> assert false)
    ["SIP/2.0 200 \r\n\r\n"; "SIP/2.0 200\r\n\r\n"];
  (match (parse "SIP/2.0 404 Not Found  \r\n\r\n").start_line with
   | Sip_headers.Response response -> assert (response.reason_phrase = "Not Found  ")
   | _ -> assert false);
  expect_error 1 "";
  expect_error 1 "INVALID\r\n\r\n";
  expect_error 1 "INVITE sip:x SIP/3.0\r\n\r\n";
  expect_error 1 "SIP/2.0 2xx No\r\n\r\n";
  expect_error 2 "INVITE sip:x SIP/2.0\r\n orphan\r\n\r\n";
  expect_error 2 "INVITE sip:x SIP/2.0\r\nBroken\r\n\r\n";
  expect_error 3 "INVITE sip:x SIP/2.0\r\nVia: x\r\n";
  expect_error 2 "INVITE sip:x SIP/2.0\r\nVia: x\n\n";
  print_endline "Test superati"
