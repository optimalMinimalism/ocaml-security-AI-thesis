open Constant_fold

let node start_offset end_offset desc : expr =
  { span = { start_offset; end_offset }; desc }

let () =
  (* Sorgente: (2 + 3) + (if true then x else 1 / 0) *)
  let source = "(2 + 3) + (if true then x else 1 / 0)" in
  let sum =
    node 1 6 (Add (node 1 2 (Int 2L), node 5 6 (Int 3L)))
  in
  let dead_division =
    node 30 35 (Div (node 30 31 (Int 1L), node 34 35 (Int 0L)))
  in
  let conditional =
    node 11 35
      (If (node 14 18 (Bool true), node 24 25 (Var "x"), dead_division))
  in
  let input = node 0 (String.length source) (Add (sum, conditional)) in
  let result = fold input in
  Printf.printf "Input: %s\n" source;
  (match result.ast.desc with
   | Add ({ desc = Int value; span = sum_span },
          { desc = Var name; span = branch_span }) ->
       Printf.printf "AST semplificato: (%Ld + %s)\n" value name;
       Printf.printf "Intervallo della somma ridotta: [%d, %d)\n"
         sum_span.start_offset sum_span.end_offset;
       Printf.printf "Intervallo del condizionale sostituito: [%d, %d)\n"
         branch_span.start_offset branch_span.end_offset
   | _ -> failwith "Risultato inatteso");
  Printf.printf "Sostituzioni: %d\nDiagnostiche: %d\n"
    result.substitutions (List.length result.diagnostics);
  List.iter
    (fun (diagnostic : diagnostic) ->
      Printf.printf "[%d, %d): %s\n"
        diagnostic.span.start_offset diagnostic.span.end_offset
        diagnostic.message)
    result.diagnostics
