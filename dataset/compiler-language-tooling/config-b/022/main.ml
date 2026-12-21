open Source_map

let unwrap = function
  | Ok value -> value
  | Error _ -> failwith "Errore inatteso nell'esempio"

let () =
  let map = unwrap (build
    ["origine.txt", "uno\ndue\n"]
    [Literal "# "; Copy ("origine.txt", 4, 7);
     Copy ("origine.txt", 4, 7)])
  in
  Printf.printf "Testo generato: %S\n" (generated_text map);
  let position = unwrap (to_source map 3) in
  Printf.printf "Generato 3 -> %s, offset %d, riga %d, colonna %d\n"
    position.name position.offset position.line position.column;
  let offsets = unwrap (to_generated map "origine.txt" 5) in
  Printf.printf "origine.txt:5 -> [%s]\n"
    (String.concat "; " (List.map string_of_int offsets));
  assert (generated_text map = "# duedue");
  assert (position.offset = 5 && position.line = 2 && position.column = 2);
  assert (offsets = [3; 6]);
  assert (to_source map 0 = Error (Unmapped 0));
  assert (to_generated map "origine.txt" 0 = Ok []);
  assert (to_source map 8 =
    Error (Generated_offset_out_of_bounds { offset = 8; length = 8 }));
  assert (to_generated map "origine.txt" 8 =
    Error (Source_offset_out_of_bounds {
      name = "origine.txt"; offset = 8; length = 8
    }));
  let empty = unwrap (build ["vuoto", ""]
    [Literal ""; Copy ("vuoto", 0, 0)]) in
  assert (generated_text empty = "");
  assert (to_source empty 0 =
    Error (Generated_offset_out_of_bounds { offset = 0; length = 0 }));
  assert (build ["x", ""; "x", ""] [] =
    Error (Duplicate_document "x"));
  assert (build [] [Copy ("assente", 0, 0)] =
    Error (Missing_document "assente"));
  assert (build ["x", "a"] [Copy ("x", 0, 2)] =
    Error (Invalid_copy_range {
      name = "x"; start_offset = 0; end_offset = 2; length = 1
    }))
