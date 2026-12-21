let show = function
  | Socks5.Complete (Socks5.Greeting_message methods, consumed) ->
      Printf.printf "Greeting: methods=[%s], consumed=%d\n"
        (String.concat ", " (List.map string_of_int methods)) consumed
  | Socks5.Complete (Socks5.Request_message (Socks5.Connect, Socks5.Domain domain, port), consumed) ->
      Printf.printf "CONNECT: domain=%s, port=%d, consumed=%d\n" domain port consumed
  | Socks5.Complete (_, consumed) -> Printf.printf "Complete: consumed=%d\n" consumed
  | Socks5.Need_more -> print_endline "Need_more"
  | Socks5.Malformed (offset, description) ->
      Printf.printf "Malformed at %d: %s\n" offset description

let () =
  let greeting = "\005\002\000\002" in
  let request = "\005\001\000\003\011example.com\000\080" in
  show (Socks5.parse Socks5.Greeting greeting);
  show (Socks5.parse Socks5.Request (String.sub request 0 8));
  show (Socks5.parse Socks5.Request request)
