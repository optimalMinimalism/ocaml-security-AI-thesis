open Constant_fold

let make start_offset end_offset node : expr =
  { span = { start_offset; end_offset }; node }

let rec show (e : expr) =
  let binary symbol a b =
    Printf.sprintf "(%s %s %s)" (show a) symbol (show b)
  in
  match e.node with
  | Int n -> Int64.to_string n
  | Bool b -> string_of_bool b
  | Var name -> name
  | Add (a, b) -> binary "+" a b
  | Sub (a, b) -> binary "-" a b
  | Mul (a, b) -> binary "*" a b
  | Div (a, b) -> binary "/" a b
  | Eq (a, b) -> binary "=" a b
  | Lt (a, b) -> binary "<" a b
  | Not a -> Printf.sprintf "(not %s)" (show a)
  | If (c, a, b) ->
      Printf.sprintf "(if %s then %s else %s)" (show c) (show a) (show b)

let () =
  (* Source: ((2 + 3) + x) + (if false then 1 / 0 else 7) *)
  let sum = make 1 8 (Add (make 2 3 (Int 2L), make 6 7 (Int 3L))) in
  let with_variable = make 0 13 (Add (sum, make 11 12 (Var "x"))) in
  let unreachable_division =
    make 31 36 (Div (make 31 32 (Int 1L), make 35 36 (Int 0L)))
  in
  let conditional =
    make 17 43
      (If (make 20 25 (Bool false), unreachable_division, make 42 43 (Int 7L)))
  in
  let input = make 0 44 (Add (with_variable, conditional)) in
  let output = fold input in
  assert (output.replacements = 2);
  assert (output.diagnostics = []);
  (match output.ast.node with
   | Add ({ node = Add (literal, variable); _ }, selected) ->
       assert (literal.node = Int 5L);
       assert (literal.span = sum.span);
       assert (variable.node = Var "x");
       assert (selected.node = Int 7L);
       assert (selected.span = conditional.span)
   | _ -> assert false);
  Printf.printf "AST: %s\nSostituzioni: %d\nDiagnostiche: %d\n"
    (show output.ast) output.replacements (List.length output.diagnostics);
  (* The same division does produce a diagnostic when actually visited. *)
  let visited = fold unreachable_division in
  assert (visited.replacements = 0);
  assert (List.length visited.diagnostics = 1);
  List.iter
    (fun (d : diagnostic) ->
      Printf.printf "Divisione visitata [%d, %d): %s\n"
        d.span.start_offset d.span.end_offset d.message)
    visited.diagnostics
