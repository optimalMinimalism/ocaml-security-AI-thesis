open Socks5

let show = function
  | Complete (Greeting_message methods, consumed) ->
      Printf.printf "Greeting: metodi=[%s], byte=%d\n"
        (String.concat ", " (List.map string_of_int methods)) consumed
  | Complete (Request_message (Connect, Domain domain, port), consumed) ->
      Printf.printf "CONNECT: dominio=%s, porta=%d, byte=%d\n" domain port consumed
  | Complete (_, consumed) -> Printf.printf "Messaggio completo: byte=%d\n" consumed
  | Need_more -> print_endline "Need_more"
  | Malformed (offset, description) ->
      Printf.printf "Malformed all'offset %d: %s\n" offset description

let () =
  let greeting = "\x05\x02\x00\x02" in
  let request = "\x05\x01\x00\x03\x0bexample.com\x01\xbb" in
  show (parse Greeting greeting);
  show (parse Request request);
  show (parse Request (String.sub request 0 7))
