open Pattern_coverage

let string_of_tuple tuple =
  "(" ^ String.concat ", " tuple ^ ")"

let string_of_tuples tuples =
  "[" ^ String.concat "; " (List.map string_of_tuple tuples) ^ "]"

let () =
  let declarations =
    [ { name = "Bool"; constructors = [ "False"; "True" ] } ]
  in
  let clauses =
    [
      (* Copre (False, False) e (True, True). *)
      { patterns = [ Any; Any ]; equalities = [ (0, 1) ] };
      (* Gia' coperta dalla prima clausola: irraggiungibile. *)
      {
        patterns = [ Constructor "True"; Constructor "True" ];
        equalities = [];
      };
      {
        patterns = [ Constructor "False"; Constructor "True" ];
        equalities = [];
      };
    ]
  in
  match analyze ~declarations ~tuple_types:[ "Bool"; "Bool" ] ~clauses with
  | Error error ->
      prerr_endline (string_of_error error);
      exit 1
  | Ok report ->
      List.iter
        (fun (clause : clause_report) ->
          Printf.printf "Clausola %d: nuove=%s; irraggiungibile=%b\n"
            clause.index (string_of_tuples clause.newly_covered)
            clause.unreachable)
        report.clauses;
      Printf.printf "Mancanti: %s\n" (string_of_tuples report.missing);
      Printf.printf "Esaustivo: %b\n" report.exhaustive
