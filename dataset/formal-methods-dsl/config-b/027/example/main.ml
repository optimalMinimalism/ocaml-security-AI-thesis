open Temporal_constraints

let z = Z.of_int
let bound = function
  | Neg_infinity -> "-infinito"
  | Pos_infinity -> "+infinito"
  | Finite n -> Z.to_string n

let print_analysis = function
  | Error message -> Printf.printf "Errore: %s\n" message
  | Satisfiable solution ->
      print_endline "Satisfiable";
      List.iter (fun (name, time) ->
        Printf.printf "  t(%s) = %s\n" name (Z.to_string time)
      ) solution.assignment;
      List.iter (fun (name, interval) ->
        Printf.printf "  %s: [%s, %s]\n"
          name (bound interval.lower) (bound interval.upper)
      ) solution.intervals
  | Unsatisfiable witness ->
      print_endline "Unsatisfiable";
      List.iter (fun e ->
        Printf.printf "  %s -> %s, peso %s, vincolo %s\n"
          e.source e.target (Z.to_string e.weight) e.constraint_id
      ) witness.cycle;
      Printf.printf "  Somma: %s\n  Identificatori: %s\n"
        (Z.to_string witness.total_weight)
        (String.concat ", " witness.constraint_ids)

let () =
  let events = ["origine"; "inizio"; "fine"] in
  let constraints = [
    { id = "inizio_min"; relation = Before ("origine", "inizio", z 2) };
    { id = "inizio_max"; relation = Within ("origine", "inizio", z 5) };
    { id = "durata"; relation = Exact ("inizio", "fine", z 3) };
  ] in
  print_endline "--- Piano soddisfacibile ---";
  print_analysis (analyze ~events ~origin:"origine" constraints);
  print_endline "--- Variante incompatibile ---";
  let impossible = constraints @ [
    { id = "scadenza"; relation = Within ("origine", "fine", z 4) }
  ] in
  print_analysis (analyze ~events ~origin:"origine" impossible)
