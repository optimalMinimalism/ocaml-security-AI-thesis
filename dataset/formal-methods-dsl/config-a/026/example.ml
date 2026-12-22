open Datalog

let atom predicate terms = { predicate; terms }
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

let goal = atom "reach" [c "a"; v "Destination"]

let string_of_origin = function
  | Fact i -> Printf.sprintf "fatto %d" i
  | Rule i -> Printf.sprintf "regola %d" i
  | Query -> "interrogazione"

let print_error = function
  | Arity_mismatch { origin; predicate; expected; actual } ->
      Printf.eprintf "%s: arità di %s attesa %d, ricevuta %d\n"
        (string_of_origin origin) predicate expected actual
  | Non_ground_fact { origin; variable } ->
      Printf.eprintf "%s: variabile %s in un fatto\n"
        (string_of_origin origin) variable
  | Unsafe_head_variable { origin; variable } ->
      Printf.eprintf "%s: variabile %s assente dal corpo\n"
        (string_of_origin origin) variable
  | Empty_body { origin } ->
      Printf.eprintf "%s: corpo vuoto\n" (string_of_origin origin)

let show_fact f =
  Printf.sprintf "%s(%s)" f.predicate_name
    (String.concat ", " (List.map (Printf.sprintf "%S") f.arguments))

let rec print_explanation depth = function
  | Initial fact ->
      Printf.printf "%s%s [iniziale]\n" (String.make depth ' ') (show_fact fact)
  | Derived { fact; rule_index; premises } ->
      Printf.printf "%s%s [regola %d]\n"
        (String.make depth ' ') (show_fact fact) rule_index;
      List.iter (print_explanation (depth + 2)) premises

let () =
  match materialize ~facts:input_facts ~rules ~query:goal () with
  | Error errors -> List.iter print_error errors; exit 1
  | Ok db ->
      print_endline "Base materializzata:";
      List.iter (fun f -> print_endline (show_fact f)) (facts db);
      print_endline "Risposte:";
      (match query db goal with
       | Error errors -> List.iter print_error errors; exit 1
       | Ok answers ->
           List.iter (fun answer ->
             print_endline (String.concat ", " (List.map (fun (name, value) ->
               Printf.sprintf "%s = %S" name value) answer))) answers);
      print_endline "Spiegazione di reach(a, c):";
      match explain db { predicate_name = "reach"; arguments = ["a"; "c"] } with
      | None -> print_endline "Fatto assente"
      | Some proof -> print_explanation 0 proof
