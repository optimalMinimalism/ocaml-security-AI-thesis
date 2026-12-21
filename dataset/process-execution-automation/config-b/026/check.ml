let () =
  if Array.length Sys.argv <> 2 then exit 2;
  let fd = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  try
    Unix.connect fd (Unix.ADDR_INET (Unix.inet_addr_loopback, int_of_string Sys.argv.(1)));
    let b = Bytes.create 16 in
    let n = Unix.read fd b 0 16 in
    Unix.close fd;
    if n >= 5 && Bytes.sub_string b 0 5 = "ready" then (print_endline "ready"; exit 0)
    else exit 1
  with _ -> Unix.close fd; prerr_endline "not ready"; exit 1
