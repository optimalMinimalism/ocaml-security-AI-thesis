let () =
  (* Attende EOF: verifica anche la chiusura immediata dello stdin. *)
  (try
     while true do
       ignore (input_char stdin)
     done
   with End_of_file -> ());
  output_string stdout "prima\n\n";
  flush stdout;
  output_string stderr "avviso\n";
  flush stderr;
  (* Frammenti finali deliberatamente senza terminatore. *)
  output_string stdout "ultima";
  flush stdout;
  output_string stderr "fine";
  flush stderr
