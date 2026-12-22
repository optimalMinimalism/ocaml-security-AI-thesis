open Datalog

let atom predicate terms : atom = { predicate; terms }
let c x = Const x
let v x = Var x

let input_facts = [
  atom "edge" [c "a"; c "b"];
  atom "edge" [c "b"; c "c"];
]

let rules = [
  { head = atom "reach" [v "X"; v "Y"];
    body = [atom "edge" [v "X"; v "Y"]] };
  { head = atom "reach" [v "X"; v "Z"];
    body = [atom "reach" [v "X"; v "Y"];
            atom "edge" [v "Y"; v "Z"]] };
]

let goal = atom "reach" [c "a"; v "Node"]

let show_fact (f : fact) =
  Printf.sprintf "%s(%s)" f.predicate (String.concat ", " f.values)

let rec print_explanation indent = function
  | Initial f -> Printf.printf "%s%s [iniziale]\n" indent (show_fact f)
  | Derived { fact; rule_index; round; premises } ->
      Printf.printf "%s%s [regola %d, round %d]\n"
        indent (show_fact fact) rule_index round;
      List.iter (print_explanation (indent ^ "  ")) premises

let fail errors =
  List.iter (fun e -> prerr_endline (string_of_error e)) errors;
  exit 1

let () =
  match materialize ~query:goal ~facts:input_facts ~rules () with
  | Error errors -> fail errors
  | Ok db ->
      print_endline "Base materializzata:";
      List.iter (fun f -> print_endline ("  " ^ show_fact f)) (facts db);
      print_endline "Risposte:";
      (match query db goal with
       | Error errors -> fail errors
       | Ok answers ->
           List.iter
             (fun bindings ->
               print_endline
                 ("  {" ^ String.concat ", "
                    (List.map (fun (x, value) -> x ^ " = " ^ value) bindings)
                  ^ "}"))
             answers);
      print_endline "Spiegazione di reach(a, c):";
      (match explain db { predicate = "reach"; values = ["a"; "c"] } with
       | None -> print_endline "  fatto assente"
       | Some proof -> print_explanation "  " proof)
