let () =
  (* Output before consuming stdin exercises simultaneous pipe handling. *)
  print_endline "fast: elaborazione in corso";
  flush stdout;
  let bytes = Bytes.create 8192 in
  let total = ref 0 in
  let rec consume () =
    let n = input stdin bytes 0 (Bytes.length bytes) in
    if n > 0 then (total := !total + n; consume ())
  in
  consume ();
  Unix.sleepf 0.05;
  Printf.printf "fast: suggerimento per %d byte\n%!" !total
