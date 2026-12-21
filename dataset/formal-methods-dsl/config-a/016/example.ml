open Datalog

let c x = Const x
let v x = Var x
let atom predicate terms = { predicate; terms }

let rec print_explanation indent = function
  | Initial fact ->
      Printf.printf "%s%s(%s) [iniziale]\n" indent fact.predicate
        (String.concat ", " fact.arguments)
  | Derived { fact; rule_index; premises } ->
      Printf.printf "%s%s(%s) [regola %d]\n" indent fact.predicate
        (String.concat ", " fact.arguments) rule_index;
      List.iter (print_explanation (indent ^ "  ")) premises

let () =
  let initial = [atom "edge" [c "a"; c "b"]; atom "edge" [c "b"; c "c"]] in
  let rules = [
    { head = atom "reach" [v "X"; v "Y"]; body = [atom "edge" [v "X"; v "Y"]] };
    { head = atom "reach" [v "X"; v "Z"];
      body = [atom "reach" [v "X"; v "Y"]; atom "edge" [v "Y"; v "Z"]] }
  ] in
  let goal = atom "reach" [c "a"; v "Y"] in
  match materialize initial rules goal with
  | Error errors -> Printf.eprintf "Programma non valido: %d errori\n" (List.length errors)
  | Ok db ->
      (match query db goal with
       | Error _ -> failwith "Interrogazione non valida"
       | Ok answers -> List.iter (fun answer ->
           List.iter (fun (name, value) -> Printf.printf "%s = %s\n" name value) answer) answers);
      match explain db { predicate = "reach"; arguments = ["a"; "c"] } with
      | None -> print_endline "Nessuna spiegazione"
      | Some explanation -> print_explanation "" explanation
