open Grammar_analysis

let show_lookahead = function Terminal s -> Printf.sprintf "%S" s | End -> "<end>"
let show_strings xs = String.concat ", " (List.map (Printf.sprintf "%S") xs)
let show_lookaheads xs = String.concat ", " (List.map show_lookahead xs)
let show_ids xs = String.concat ", " (List.map string_of_int xs)

let show_cell cell =
  Printf.printf "  (%S, %s) -> [%s]\n"
    cell.nonterminal (show_lookahead cell.lookahead) (show_ids cell.production_ids)

let () =
  let grammar = {
    start = "S";
    productions = [
      { id = 1; lhs = "S"; rhs = [N "A"] };
      { id = 2; lhs = "A"; rhs = [] };
      { id = 3; lhs = "A"; rhs = [T "a"] };
      { id = 4; lhs = "A"; rhs = [T "a"; T "b"] };
    ];
  } in
  match analyze grammar with
  | Error errors -> List.iter (Printf.printf "Error: %s\n") errors
  | Ok report ->
      Printf.printf "Nullable: [%s]\n" (show_strings report.nullable);
      List.iter (fun (n, xs) -> Printf.printf "FIRST(%s): [%s]\n" n (show_strings xs)) report.first;
      List.iter (fun (n, xs) -> Printf.printf "FOLLOW(%s): [%s]\n" n (show_lookaheads xs)) report.follow;
      print_endline "Table:";
      List.iter show_cell report.table;
      print_endline "Conflicts:";
      List.iter show_cell report.conflicts
