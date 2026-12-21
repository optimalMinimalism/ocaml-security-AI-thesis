open Type_session

let span start_offset end_offset = { start_offset; end_offset }
let expr start_offset end_offset node : expr =
  { span = span start_offset end_offset; node }
let command start_offset end_offset action : command =
  { span = span start_offset end_offset; action }

let origin_text = function
  | Variable_lookup -> "ricerca variabile"
  | Application -> "applicazione"
  | If_condition -> "condizione di if"
  | If_branches -> "rami di if"
  | Undo_history -> "cronologia undo"

let print_diagnostic (diagnostic : diagnostic) =
  let message =
    match diagnostic.kind with
    | Unknown_variable name -> "variabile sconosciuta: " ^ name
    | Constructor_mismatch { left; right } ->
        "tipi incompatibili: " ^ left ^ " e " ^ right
    | Infinite_type { left; right } ->
        "tipo ricorsivo implicito: " ^ left ^ " e " ^ right
    | Empty_history -> "nessuna dichiarazione da annullare"
  in
  Printf.printf "Errore [%d,%d), %s: %s\n"
    diagnostic.span.start_offset diagnostic.span.end_offset
    (origin_text diagnostic.origin) message

let print_report report =
  (match report.outcome with
   | Declared (name, scheme) -> Printf.printf "Declare %s: %s\n" name scheme
   | Queried scheme -> Printf.printf "Query: %s\n" scheme
   | Undone name -> Printf.printf "Undo: %s\n" name
   | Failed diagnostic -> print_diagnostic diagnostic);
  print_endline "Binding visibili:";
  List.iter
    (fun (name, scheme) -> Printf.printf "  %s: %s\n" name scheme)
    report.bindings;
  print_newline ()

let () =
  let identity = expr 0 10 (Fun ("x", expr 9 10 (Var "x"))) in
  let integer_use =
    expr 20 24 (Apply (expr 20 22 (Var "id"), expr 23 24 (Int 1)))
  in
  let boolean_use =
    expr 26 33 (Apply (expr 26 28 (Var "id"), expr 29 33 (Bool true)))
  in
  let self_application =
    expr 40 52
      (Fun ("x", expr 49 52
        (Apply (expr 49 50 (Var "x"), expr 51 52 (Var "x")))))
  in
  let commands = [
    command 0 10 (Declare ("id", identity));
    command 19 34 (Query (expr 19 34 (Pair (integer_use, boolean_use))));
    command 40 52 (Declare ("bad", self_application));
    command 60 65 (Declare ("id", expr 64 65 (Int 7)));
    command 70 74 Undo;
  ] in
  List.iter print_report (run commands)
