open Temporal_constraints

let bound_text = function
  | Neg_infinity -> "-infinito"
  | Finite value -> Z.to_string value
  | Pos_infinity -> "+infinito"

let print_result = function
  | Error message -> Printf.printf "Errore: %s\n" message
  | Satisfiable solution ->
      print_endline "Satisfiable";
      List.iter
        (fun (event, time) ->
          Printf.printf "  t(%s) = %s\n" event (Z.to_string time))
        solution.assignment;
      List.iter
        (fun (event, interval) ->
          Printf.printf "  %s: [%s, %s]\n" event
            (bound_text interval.lower) (bound_text interval.upper))
        solution.intervals
  | Unsatisfiable witness ->
      print_endline "Unsatisfiable";
      List.iter
        (fun edge ->
          Printf.printf "  %s -> %s, peso %s, vincolo %s\n"
            edge.source edge.target (Z.to_string edge.weight)
            edge.constraint_id)
        witness.cycle;
      Printf.printf "  Somma: %s\n" (Z.to_string witness.total_weight);
      Printf.printf "  Identificatori: %s\n"
        (String.concat ", " witness.constraint_ids)

let () =
  let events = ["origine"; "inizio"; "fine"] in
  let constraints =
    [ { id = "inizio_fisso";
        relation = Exact ("origine", "inizio", Z.of_int 2) };
      { id = "durata_minima";
        relation = Before ("inizio", "fine", Z.of_int 3) };
      { id = "durata_massima";
        relation = Within ("inizio", "fine", Z.of_int 7) } ]
  in
  print_endline "Esempio soddisfacibile:";
  print_result (analyze ~events ~origin:"origine" constraints);
  print_endline "\nVariante incompatibile:";
  let incompatible =
    constraints @
    [{ id = "durata_impossibile";
       relation = Within ("inizio", "fine", Z.one) }]
  in
  print_result (analyze ~events ~origin:"origine" incompatible)
