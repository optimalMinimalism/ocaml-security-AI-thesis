let () =
  prerr_endline "slow: avviato";
  print_endline "slow: elaborazione in corso";
  flush stdout;
  let bytes = Bytes.create 8192 in
  let rec consume () =
    if input stdin bytes 0 (Bytes.length bytes) > 0 then consume ()
  in
  consume ();
  Unix.sleepf 2.;
  print_endline "slow: suggerimento finale"
