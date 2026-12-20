open Grammar_analysis

let grammar = {
  start = "S";
  productions = [
    { id = 1; lhs = "S"; rhs = [N "A"; T "a"] };
    { id = 2; lhs = "S"; rhs = [T "a"] };
    { id = 3; lhs = "A"; rhs = [] };
  ];
}

let show_name name = Printf.sprintf "%S" name

let show_lookahead = function
  | Terminal name -> "Terminal(" ^ show_name name ^ ")"
  | End -> "End"

let show_set show values =
  "{" ^ String.concat ", " (List.map show values) ^ "}"

let print_cell (cell : cell) =
  Printf.printf "  (%s, %s) -> %s\n"
    (show_name cell.nonterminal)
    (show_lookahead cell.lookahead)
    (show_set string_of_int cell.production_ids)

let () =
  match analyze grammar with
  | Error errors ->
      List.iter prerr_endline errors;
      exit 1
  | Ok report ->
      Printf.printf "Annullabili: %s\n" (show_set show_name report.nullable);
      List.iter
        (fun (name, terminals) ->
          Printf.printf "FIRST(%s) = %s\n"
            (show_name name) (show_set show_name terminals))
        report.first;
      List.iter
        (fun (name, lookaheads) ->
          Printf.printf "FOLLOW(%s) = %s\n"
            (show_name name) (show_set show_lookahead lookaheads))
        report.follow;
      print_endline "Celle:";
      List.iter print_cell report.cells;
      print_endline "Conflitti:";
      List.iter print_cell report.conflicts;
      Printf.printf "LL(1): %b\n" (report.conflicts = [])
