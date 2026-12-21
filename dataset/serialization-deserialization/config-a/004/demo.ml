let example_v1 = {|(layout (version 1)
  (split
    (children
      (3 (panel (title "Editor principale") (tabs main.ml util.ml) (id editor)))
      (1 (split
        (axis vertical)
        (children
          (2 (panel (id explorer) (title File) (tabs progetto)))
          (1 (panel (id console) (title Console) (open false) (tabs)))))))
    (axis horizontal)))|}

let () =
  match Layout_sexp.decode example_v1 with
  | Error error ->
      prerr_endline (Layout_sexp.string_of_decode_error error);
      exit 1
  | Ok layout ->
      let encoded = Layout_sexp.encode layout in
      (* Verifica anche il round-trip del documento esportato. *)
      match Layout_sexp.decode encoded with
      | Ok restored when restored = layout -> print_endline encoded
      | Ok _ -> prerr_endline "Round-trip non riuscito"; exit 1
      | Error error ->
          prerr_endline (Layout_sexp.string_of_decode_error error);
          exit 1
