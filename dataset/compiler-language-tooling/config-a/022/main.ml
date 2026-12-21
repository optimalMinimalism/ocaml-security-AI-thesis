open Source_map

let string_of_error = function
  | Duplicate_document name -> Printf.sprintf "Documento duplicato: %S" name
  | Missing_document name -> Printf.sprintf "Documento assente: %S" name
  | Invalid_copy_range { document; start_offset; end_offset; length } ->
      Printf.sprintf "Intervallo [%d, %d) non valido in %S (lunghezza %d)"
        start_offset end_offset document length
  | Generated_offset_out_of_bounds { offset; length } ->
      Printf.sprintf "Offset generato %d fuori dai limiti (lunghezza %d)"
        offset length
  | Source_offset_out_of_bounds { document; offset; length } ->
      Printf.sprintf "Offset sorgente %d fuori dai limiti in %S (lunghezza %d)"
        offset document length
  | Unmapped -> "Posizione non mappata"

let require = function
  | Ok value -> value
  | Error error ->
      prerr_endline (string_of_error error);
      exit 1

let () =
  let documents = [{ name = "origine.txt"; content = "ab\ncd" }] in
  let fragments = [
    Literal ">";
    Copy ("origine.txt", 0, 4);
    Copy ("origine.txt", 0, 4);
  ] in
  let map = require (build documents fragments) in
  Printf.printf "Testo generato: %S\n" (generated_text map);
  let source = require (to_source map 4) in
  Printf.printf "Generato 4 -> %s, offset %d, riga %d, colonna %d\n"
    source.document source.offset source.line source.column;
  let offsets = require (to_generated map "origine.txt" 3) in
  Printf.printf "origine.txt, offset 3 -> [%s]\n"
    (String.concat "; " (List.map string_of_int offsets));
  (match to_source map 0 with
   | Error Unmapped -> print_endline "Generato 0 -> Unmapped"
   | Error error -> failwith (string_of_error error)
   | Ok _ -> failwith "Il frammento letterale dovrebbe essere non mappato");
  let uncopied = require (to_generated map "origine.txt" 4) in
  Printf.printf "origine.txt, offset 4 -> [%s]\n"
    (String.concat "; " (List.map string_of_int uncopied))
