open Constant_fold

let span = { start_offset = 0; end_offset = 1 }
let make node = { span; node }

let rec show expr =
  match expr.node with
  | Int n -> Int64.to_string n
  | Bool b -> string_of_bool b
  | Var name -> name
  | Add (a, b) -> "(" ^ show a ^ " + " ^ show b ^ ")"
  | Sub (a, b) -> "(" ^ show a ^ " - " ^ show b ^ ")"
  | Mul (a, b) -> "(" ^ show a ^ " * " ^ show b ^ ")"
  | Div (a, b) -> "(" ^ show a ^ " / " ^ show b ^ ")"
  | Eq (a, b) -> "(" ^ show a ^ " = " ^ show b ^ ")"
  | Lt (a, b) -> "(" ^ show a ^ " < " ^ show b ^ ")"
  | Not a -> "(not " ^ show a ^ ")"
  | If (c, a, b) ->
      "(if " ^ show c ^ " then " ^ show a ^ " else " ^ show b ^ ")"

let () =
  (* if true then (2 + 3) + x else 1 / 0 *)
  let expression =
    make (If (
      make (Bool true),
      make (Add (make (Add (make (Int 2L), make (Int 3L))), make (Var "x"))),
      make (Div (make (Int 1L), make (Int 0L)))))
  in
  let result = fold expression in
  Printf.printf "Espressione: %s\nSostituzioni: %d\nDiagnostiche: %d\n"
    (show result.expr) result.substitutions (List.length result.diagnostics);
  List.iter
    (fun (diagnostic : diagnostic) ->
      Printf.printf "[%d, %d): %s\n"
        diagnostic.span.start_offset diagnostic.span.end_offset diagnostic.message)
    result.diagnostics
