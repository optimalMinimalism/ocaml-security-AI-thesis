open Type_session

let span = { start_pos = 0; end_pos = 1 }
let e node = { node; span }
let c action = { action; span }
let var name = e (Var name)
let apply f x = e (Apply (f, x))

let origin = function
  | Application -> "application"
  | If_condition -> "if condition"
  | If_branches -> "if branches"

let print_diagnostic d =
  Printf.printf "error at %d-%d: " d.span.start_pos d.span.end_pos;
  match d.kind with
  | Unknown_variable name -> Printf.printf "unknown variable %s" name
  | Empty_history -> print_string "nothing to undo"
  | Type_mismatch { origin = o; left; right } ->
      Printf.printf "%s: incompatible %s and %s" (origin o) left right
  | Recursive_type { origin = o; left; right } ->
      Printf.printf "%s: recursive type in %s and %s" (origin o) left right

let print_report report =
  (match report.outcome with
   | Declared (name, scheme) -> Printf.printf "declared %s : %s" name scheme
   | Queried scheme -> Printf.printf "query : %s" scheme
   | Undone name -> Printf.printf "undid %s" name
   | Error diagnostic -> print_diagnostic diagnostic);
  print_newline ();
  print_endline "  globals:";
  List.iter (fun (name, scheme) -> Printf.printf "    %s : %s\n" name scheme) report.bindings

let () =
  let commands = [
    c (Declare ("id", e (Fun ("x", var "x"))));
    c (Query (e (Pair (apply (var "id") (e (Int 1)),
                           apply (var "id") (e (Bool true))))));
    c (Declare ("bad", e (Fun ("x", apply (var "x") (var "x")))));
    c (Declare ("id", e (Int 42)));
    c Undo;
  ] in
  List.iter print_report (run commands)
