open Temporal_constraints

let z = Z.of_int
let show_bound = function
  | Neg_infinity -> "-inf"
  | Pos_infinity -> "+inf"
  | Finite x -> Z.to_string x

let show = function
  | Error message -> Printf.printf "Errore: %s\n" message
  | Satisfiable { assignment; intervals } ->
      print_endline "Satisfiable";
      List.iter (fun (name, time) ->
        Printf.printf "  %s = %s\n" name (Z.to_string time)) assignment;
      List.iter (fun (name, range) ->
        Printf.printf "  %s: [%s, %s]\n" name
          (show_bound range.lower) (show_bound range.upper)) intervals
  | Unsatisfiable { cycle } ->
      print_endline "Unsatisfiable; ciclo:";
      List.iter (fun e ->
        Printf.printf "  %s --(%s, %s)--> %s\n" e.src e.constraint_id
          (Z.to_string e.weight) e.dst) cycle;
      Printf.printf "  somma = %s\n"
        (Z.to_string (List.fold_left (fun sum e -> Z.add sum e.weight) Z.zero cycle))

let () =
  let events = ["origine"; "inizio"; "fine"] in
  let constraints = [
    { id = "inizio_fisso"; kind = Exact ("origine", "inizio", z 2) };
    { id = "durata_minima"; kind = Before ("inizio", "fine", z 3) };
    { id = "durata_massima"; kind = Within ("inizio", "fine", z 5) };
  ] in
  show (analyze ~events ~origin:"origine" constraints);
  let incompatible = constraints @ [
    { id = "scadenza"; kind = Within ("origine", "fine", z 4) }
  ] in
  show (analyze ~events ~origin:"origine" incompatible)
