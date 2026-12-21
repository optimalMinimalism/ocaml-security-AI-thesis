open Grammar_analysis

let show_lookahead = function Terminal s -> Printf.sprintf "%S" s | End -> "$"
let show_list f xs = "[" ^ String.concat "; " (List.map f xs) ^ "]"
let show_cell c =
  Printf.printf "  (%S, %s) -> %s\n" c.nonterminal (show_lookahead c.lookahead)
    (show_list string_of_int c.production_ids)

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
  | Error errors -> List.iter print_endline errors
  | Ok report ->
      Printf.printf "Annullabili: %s\n" (show_list (Printf.sprintf "%S") report.nullable);
      List.iter (fun (n, xs) -> Printf.printf "FIRST(%s) = %s\n" n (show_list (Printf.sprintf "%S") xs)) report.first;
      List.iter (fun (n, xs) -> Printf.printf "FOLLOW(%s) = %s\n" n (show_list show_lookahead xs)) report.follow;
      print_endline "Tabella:";
      List.iter show_cell report.table;
      print_endline "Conflitti:";
      List.iter show_cell report.conflicts
