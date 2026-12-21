let emit channel text =
  output_string channel text;
  flush channel

let () =
  (* Verifica anche che il chiamante abbia chiuso stdin. *)
  (match input_char stdin with
   | _ -> failwith "stdin doveva essere chiuso"
   | exception End_of_file -> ());
  emit stdout "prima riga stdout\n";
  Unix.sleepf 0.03;
  emit stderr "prima riga stderr\n";
  Unix.sleepf 0.03;
  emit stdout "\n";
  emit stderr "seconda riga stderr\n";
  Unix.sleepf 0.03;
  emit stdout "ultima porzione stdout";
  emit stderr "ultima porzione stderr";
  exit 7
