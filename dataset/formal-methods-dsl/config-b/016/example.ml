open Datalog

let atom predicate terms = { predicate; terms }
let c x = Const x
let v x = Var x

let input = [atom "edge" [c "a"; c "b"]; atom "edge" [c "b"; c "c"]]
let rules = [
  { head = atom "reach" [v "X"; v "Y"]; body = [atom "edge" [v "X"; v "Y"]] };
  { head = atom "reach" [v "X"; v "Z"];
    body = [atom "reach" [v "X"; v "Y"]; atom "edge" [v "Y"; v "Z"]] }
]
let goal = atom "reach" [c "a"; v "Node"]

let rec print_explanation indent = function
  | Initial f -> Printf.printf "%s%s(%s) [initial]\n" indent f.predicate (String.concat ", " f.arguments)
  | Derived { fact; rule_index; premises } ->
      Printf.printf "%s%s(%s) [rule %d]\n" indent fact.predicate
        (String.concat ", " fact.arguments) rule_index;
      List.iter (print_explanation (indent ^ "  ")) premises

let () =
  match materialize input rules goal with
  | Error errors -> Printf.eprintf "Validation failed: %d error(s)\n" (List.length errors); exit 1
  | Ok db ->
      (match query db goal with
       | Error _ -> failwith "Unexpected query validation error"
       | Ok answers -> List.iter (fun bindings ->
           List.iter (fun (name, value) -> Printf.printf "%s = %s\n" name value) bindings) answers);
      match explain db { predicate = "reach"; arguments = ["a"; "c"] } with
      | None -> failwith "Expected reach(a, c)"
      | Some tree -> print_explanation "" tree
