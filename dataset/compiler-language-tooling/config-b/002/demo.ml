open Grammar_analysis

let lookahead_text = function
  | Terminal name -> Printf.sprintf "T(%S)" name
  | End -> "End"

let list_text show values =
  "[" ^ String.concat "; " (List.map show values) ^ "]"

let print_cell cell =
  Printf.printf "  (%s, %s) -> %s\n"
    cell.nonterminal (lookahead_text cell.lookahead)
    (list_text string_of_int cell.production_ids)

let show title grammar =
  Printf.printf "=== %s ===\n" title;
  match analyze grammar with
  | Error errors -> List.iter print_endline errors
  | Ok report ->
      Printf.printf "Annullabili: %s\n" (list_text Fun.id report.nullable);
      List.iter
        (fun (name, terminals) ->
          Printf.printf "FIRST(%s) = %s\n" name
            (list_text (Printf.sprintf "%S") terminals))
        report.first;
      List.iter
        (fun (name, lookaheads) ->
          Printf.printf "FOLLOW(%s) = %s\n" name
            (list_text lookahead_text lookaheads))
        report.follow;
      print_endline "Celle:";
      List.iter print_cell report.cells;
      Printf.printf "Conflitti: %d\n" (List.length report.conflicts);
      List.iter print_cell report.conflicts

let () =
  show "Epsilon"
    { start = "S"; productions = [{ id = 1; lhs = "S"; rhs = [] }] };
  show "Conflitto"
    { start = "S";
      productions = [
        { id = 10; lhs = "S"; rhs = [T "a"] };
        { id = 2; lhs = "S"; rhs = [T "a"; T "b"] };
      ] }
