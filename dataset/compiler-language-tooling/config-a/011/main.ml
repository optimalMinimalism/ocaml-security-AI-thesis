open Constant_fold

let node start_offset end_offset desc =
  { span = { start_offset; end_offset }; desc }

let () =
  (* if true then (2 + 3) + x else 1 / 0 *)
  let condition = node 3 7 (Bool true) in
  let sum = node 14 19 (Add (node 14 15 (Int 2L), node 18 19 (Int 3L))) in
  let selected = node 13 24 (Add (sum, node 23 24 (Var "x"))) in
  let unselected = node 30 35 (Div (node 30 31 (Int 1L), node 34 35 (Int 0L))) in
  let input = node 0 35 (If (condition, selected, unselected)) in
  let result = fold input in
  (match result.expr.desc with
   | Add ({ desc = Int n; _ }, { desc = Var name; _ }) ->
       Printf.printf "Espressione: %Ld + %s\n" n name
   | _ -> print_endline "Forma inattesa");
  Printf.printf "Sostituzioni: %d; diagnostiche: %d\n"
    result.substitutions (List.length result.diagnostics)
