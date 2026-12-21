let version_1 = {|(layout
  (version 1)
  (split
    (children
      (3 (panel (title "Editor principale") (tabs "main.ml" "layout.ml") (id editor)))
      (2 (split
           (axis vertical)
           (children
             (1 (panel (id explorer) (title File) (tabs progetto)))
             (4 (panel (tabs log) (open false) (title Console) (id console)))))))
    (axis horizontal)))|}

let () =
  match Layout_sexp.decode version_1 with
  | Ok layout -> print_endline (Layout_sexp.encode layout)
  | Error error ->
      prerr_endline (Layout_sexp.string_of_decode_error error);
      exit 1
