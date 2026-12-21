open Temporal_constraints

let z = Z.of_int
let events = ["origine"; "inizio"; "fine"]
let base = [
  { id = "inizio_esatto"; relation = Exact ("origine", "inizio", z 2) };
  { id = "durata_minima"; relation = Before ("inizio", "fine", z 3) };
  { id = "durata_massima"; relation = Within ("inizio", "fine", z 5) };
]

let string_of_bound = function
  | Neg_infinity -> "-infinito"
  | Pos_infinity -> "+infinito"
  | Finite n -> Z.to_string n

let show constraints =
  match analyze ~events ~origin:"origine" ~constraints with
  | Error message -> Printf.printf "Errore: %s\n" message
  | Satisfiable { assignment; intervals } ->
      print_endline "Soddisfacibile:";
      List.iter (fun (name, time) -> Printf.printf "  %s = %s\n" name (Z.to_string time)) assignment;
      List.iter
        (fun (name, interval) ->
          Printf.printf "  %s in [%s, %s]\n" name
            (string_of_bound interval.lower) (string_of_bound interval.upper))
        intervals
  | Unsatisfiable cycle ->
      print_endline "Incompatibile; ciclo testimone:";
      List.iter
        (fun edge ->
          Printf.printf "  %s --(%s, %s)--> %s\n"
            edge.source edge.constraint_id (Z.to_string edge.weight) edge.target)
        cycle;
      let total = List.fold_left (fun sum edge -> Z.add sum edge.weight) Z.zero cycle in
      Printf.printf "  Somma dei pesi: %s\n" (Z.to_string total)

let () =
  show base;
  print_endline "\nVariante incompatibile:";
  show (base @ [{ id = "durata_impossibile"; relation = Within ("inizio", "fine", z 1) }])
