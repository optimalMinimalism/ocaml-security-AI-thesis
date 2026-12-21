let () =
  let port = int_of_string Sys.argv.(Array.length Sys.argv - 1) in
  let socket = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  try
    Unix.connect socket (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
    Unix.close socket;
    print_endline "ready"
  with ex ->
    Unix.close socket;
    prerr_endline (Printexc.to_string ex);
    exit 1
