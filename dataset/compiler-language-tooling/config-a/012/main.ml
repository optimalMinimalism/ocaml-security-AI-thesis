open Source_map

let () =
  let documents = [{ name = "input"; content = "hello\nworld" }] in
  let fragments = [Literal "> "; Copy ("input", 0, 5); Literal " / "; Copy ("input", 0, 5)] in
  match build documents fragments with
  | Error _ -> failwith "Impossibile costruire la mappa"
  | Ok map ->
      Printf.printf "Testo generato: %s\n" (generated_text map);
      (match to_source map 3 with
       | Ok p -> Printf.printf "Generato 3 -> %s byte %d, riga %d, colonna %d\n" p.name p.offset p.line p.column
       | Error _ -> failwith "Traduzione generata non riuscita");
      (match to_generated map "input" 1 with
       | Ok offsets -> Printf.printf "input byte 1 -> [%s]\n" (String.concat "; " (List.map string_of_int offsets))
       | Error _ -> failwith "Traduzione sorgente non riuscita")
