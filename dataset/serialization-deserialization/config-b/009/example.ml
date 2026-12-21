let input = {|
(layout (version 1)
  (split (axis horizontal)
    (children
      (2 (panel (id editor) (title "Editor") (tabs main.ml)))
      (1 (split (axis vertical)
           (children
             (3 (panel (id console) (title "Console") (tabs output errors)))
             (1 (panel (id search) (title "Search") (open false) (tabs)))))))))
|}

let string_of_path path =
  let element = function
    | Layout_sexp.Child index -> Printf.sprintf "[%d]" index
    | Layout_sexp.Field name -> "." ^ name
  in
  "$" ^ String.concat "" (List.map element path)

let () =
  match Layout_sexp.decode input with
  | Ok layout -> print_endline (Layout_sexp.encode layout)
  | Error error ->
      Printf.eprintf "%s: %s\n" (string_of_path error.path) error.message;
      exit 1
