let () =
  if Array.length Sys.argv <> 3 then (prerr_endline "usage: service RELEASE PORT"; exit 2);
  let release = Sys.argv.(1) and port = int_of_string Sys.argv.(2) in
  let fail_file = Filename.concat release ("fail-" ^ string_of_int port) in
  if Sys.file_exists fail_file then (prerr_endline "simulated startup failure"; exit 1);
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.setsockopt socket Unix.SO_REUSEADDR true;
  Unix.bind socket (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
  Unix.listen socket 16;
  Printf.printf "serving %s on %d\n%!" release port;
  while true do
    let client, _ = Unix.accept socket in
    Unix.close client
  done
