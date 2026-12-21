open Source_map

let () =
  let documents = [{ name = "input.txt"; content = "abc\ndef" }] in
  let fragments = [Literal "> "; Copy ("input.txt", 4, 7); Copy ("input.txt", 4, 7)] in
  match build documents fragments with
  | Error _ -> failwith "Errore nella costruzione della mappa"
  | Ok map ->
      Printf.printf "Testo generato: %S\n" (generated_text map);
      (match to_source map 3 with
       | Ok p ->
           Printf.printf "Generato 3 -> %s offset %d, riga %d, colonna %d\n"
             p.name p.offset p.line p.column
       | Error _ -> failwith "Traduzione generata non riuscita");
      (match to_generated map "input.txt" 5 with
       | Ok offsets ->
           Printf.printf "input.txt offset 5 ->";
           List.iter (Printf.printf " %d") offsets;
           print_newline ()
       | Error _ -> failwith "Traduzione sorgente non riuscita")
