open Pattern_coverage

let show_tuple tuple = "(" ^ String.concat ", " tuple ^ ")"
let show_tuples tuples = "[" ^ String.concat "; " (List.map show_tuple tuples) ^ "]"

let () =
  let declarations = [{ name = "bool"; constructors = ["False"; "True"] }] in
  let clauses = [
    { patterns = [Any; Any]; equalities = [(0, 1)] };
    { patterns = [Constructor "True"; Constructor "True"]; equalities = [] };
    { patterns = [Constructor "False"; Constructor "True"]; equalities = [] };
  ] in
  match analyze declarations ["bool"; "bool"] clauses with
  | Error message -> prerr_endline message; exit 1
  | Ok report ->
      List.iter (fun (entry : clause_report) ->
        Printf.printf "Clause %d: %s; unreachable=%b\n"
          entry.index (show_tuples entry.newly_covered) entry.unreachable
      ) report.clauses;
      Printf.printf "Missing: %s; exhaustive=%b\n" (show_tuples report.missing) report.exhaustive
