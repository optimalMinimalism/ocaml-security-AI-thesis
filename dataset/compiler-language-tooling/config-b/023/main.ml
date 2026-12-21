open Pattern_coverage

let show_tuple tuple = "(" ^ String.concat ", " tuple ^ ")"

let show_tuples tuples =
  "[" ^ String.concat "; " (List.map show_tuple tuples) ^ "]"

let () =
  let declarations = [
    { name = "Bool"; constructors = ["False"; "True"] }
  ] in
  let clauses = [
    (* Copre per la prima volta (False, False) e (True, True). *)
    { patterns = [Any; Any]; equalities = [(0, 1)] };
    (* Già coperta dalla clausola precedente: irraggiungibile. *)
    {
      patterns = [Constructor "False"; Constructor "False"];
      equalities = [];
    };
    {
      patterns = [Constructor "False"; Constructor "True"];
      equalities = [];
    };
  ] in
  match analyze ~declarations ~tuple_types:["Bool"; "Bool"] ~clauses with
  | Error error ->
      prerr_endline (error_to_string error);
      exit 1
  | Ok report ->
      List.iter
        (fun clause_report ->
          Printf.printf "Clausola %d: nuove=%s; irraggiungibile=%b\n"
            clause_report.clause_index
            (show_tuples clause_report.newly_covered)
            clause_report.unreachable)
        report.clause_reports;
      Printf.printf "Mancanti: %s\nEsaustivo: %b\n"
        (show_tuples report.missing) report.exhaustive
