let () =
  output_string stderr "Fornitore lento avviato\n";
  flush stderr;
  output_string stdout "Suggerimento lento: ";
  flush stdout;
  let chunk = Bytes.create 16384 in
  let total = ref 0 in
  let rec consume () =
    let n = input stdin chunk 0 (Bytes.length chunk) in
    if n > 0 then (total := !total + n; consume ())
  in
  consume ();
  Unix.sleepf 2.0;
  Printf.printf "%d byte ricevuti\n%!" !total
