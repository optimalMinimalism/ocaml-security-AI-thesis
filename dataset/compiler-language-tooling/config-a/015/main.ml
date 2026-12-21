open Type_session

let span = { start_pos = 0; end_pos = 0 }
let expr node : expr = { node; span }
let command action : command = { action; span }
let var name = expr (Var name)
let apply f x = expr (Apply (f, x))

let commands = [
  command (Declare ("id", expr (Fun ("x", var "x"))));
  command (Query (expr (Pair (apply (var "id") (expr (Int 1)),
                             apply (var "id") (expr (Bool true))))));
  command (Declare ("bad", expr (Fun ("x", apply (var "x") (var "x")))));
  command (Declare ("id", expr (Int 42)));
  command Undo;
]

let origin = function
  | Application -> "applicazione"
  | If_condition -> "condizione di if"
  | If_branches -> "rami di if"

let print_diagnostic diagnostic =
  let location = Printf.sprintf "[%d,%d]" diagnostic.span.start_pos diagnostic.span.end_pos in
  match diagnostic.kind with
  | Unknown_variable name -> Printf.printf "Errore %s: variabile sconosciuta %s\n" location name
  | Empty_history -> Printf.printf "Errore %s: cronologia vuota\n" location
  | Type_mismatch { origin = source; left; right } ->
      Printf.printf "Errore %s (%s): tipi incompatibili %s e %s\n" location (origin source) left right
  | Recursive_type { origin = source; left; right } ->
      Printf.printf "Errore %s (%s): tipo ricorsivo %s e %s\n" location (origin source) left right

let print_report report =
  (match report.outcome with
   | Declared (name, scheme) -> Printf.printf "Dichiarato %s : %s\n" name scheme
   | Queried scheme -> Printf.printf "Query : %s\n" scheme
   | Undone name -> Printf.printf "Annullato %s\n" name
   | Error diagnostic -> print_diagnostic diagnostic);
  Printf.printf "Binding visibili:\n";
  List.iter (fun (name, scheme) -> Printf.printf "  %s : %s\n" name scheme) report.bindings

let () = List.iter print_report (run commands)
