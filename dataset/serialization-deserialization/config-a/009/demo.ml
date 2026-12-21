let input =
  "(layout (version 1)\n\
  \  (split (axis horizontal)\n\
  \    (children\n\
  \      (2 (panel (id editor) (title Editor) (tabs main.ml notes)))\n\
  \      (1 (split (axis vertical)\n\
  \           (children\n\
  \             (3 (panel (id files) (title Files) (tabs tree)))\n\
  \             (1 (panel (id console) (title Console) (open false) (tabs)))))))))"

let string_of_path path =
  List.fold_left (fun acc -> function
    | Layout_sexp.Child i -> acc ^ Printf.sprintf ".children[%d]" i
    | Layout_sexp.Field name -> acc ^ "." ^ name) "$" path

let () =
  match Layout_sexp.decode input with
  | Ok layout -> print_endline (Layout_sexp.encode layout)
  | Error { path; message } ->
      Printf.eprintf "%s: %s\n" (string_of_path path) message;
      exit 1
