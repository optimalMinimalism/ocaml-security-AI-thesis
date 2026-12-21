let () =
  if Array.length Sys.argv <> 3 then (prerr_endline "service RELEASE PORT"; exit 2);
  let release = Sys.argv.(1) and port = int_of_string Sys.argv.(2) in
  if Sys.file_exists (Filename.concat release ("fail-" ^ string_of_int port)) then
    (prerr_endline "simulated startup failure"; exit 1);
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.setsockopt socket Unix.SO_REUSEADDR true;
  Unix.bind socket (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
  Unix.listen socket 16;
  Printf.printf "service %s listening on %d\n%!" release port;
  while true do
    let client, _ = Unix.accept socket in
    ignore (Unix.write_substring client "ready\n" 0 6);
    Unix.close client
  done
