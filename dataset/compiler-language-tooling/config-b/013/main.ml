open Pattern_coverage

let print_tuple tuple = Printf.printf "(%s)" (String.concat ", " tuple)

let print_tuples tuples =
  match tuples with
  | [] -> print_string "nessuna"
  | _ ->
      List.iteri (fun i tuple -> if i > 0 then print_string ", "; print_tuple tuple) tuples

let () =
  let declarations = [{ name = "bool"; constructors = ["False"; "True"] }] in
  let tuple_types = ["bool"; "bool"] in
  let clauses = [
    { patterns = [Any; Any]; equalities = [(0, 1)] };
    { patterns = [Constructor "True"; Constructor "True"]; equalities = [] };
    { patterns = [Constructor "False"; Constructor "True"]; equalities = [] };
  ] in
  match analyze declarations tuple_types clauses with
  | Error message -> prerr_endline message; exit 1
  | Ok report ->
      List.iter (fun entry ->
        Printf.printf "Clausola %d: " entry.index;
        print_tuples entry.first_covered;
        Printf.printf "; irraggiungibile: %b\n" entry.unreachable
      ) report.clauses;
      print_string "Mancanti: ";
      print_tuples report.missing;
      Printf.printf "\nEsaustivo: %b\n" report.exhaustive
