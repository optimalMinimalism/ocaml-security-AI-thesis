open Grammar_analysis

let ok grammar =
  match analyze grammar with
  | Ok report -> report
  | Error errors -> failwith (String.concat "; " errors)

let p id lhs rhs = { id; lhs; rhs }

let () =
  let epsilon = ok { start = "S"; productions = [p 1 "S" []] } in
  assert (epsilon.nullable = ["S"]);
  assert (epsilon.first = ["S", []]);
  assert (epsilon.follow = ["S", [End]]);
  assert (epsilon.cells =
    [{ nonterminal = "S"; lookahead = End; production_ids = [1] }]);
  let productions = [
    p 8 "S" [N "A"; N "B"];
    p 3 "A" [N "A"];
    p 2 "A" [];
    p 9 "B" [T "b"];
    p 4 "B" [];
  ] in
  let cyclic = ok { start = "S"; productions } in
  assert (cyclic.nullable = ["A"; "B"; "S"]);
  assert (cyclic.first = ["A", []; "B", ["b"]; "S", ["b"]]);
  assert (cyclic.follow =
    ["A", [Terminal "b"; End]; "B", [End]; "S", [End]]);
  assert (List.length cyclic.conflicts = 2);
  assert (cyclic = ok { start = "S"; productions = List.rev productions });
  let dead_cycle = ok {
    start = "A";
    productions = [p 1 "A" [N "B"]; p 2 "B" [N "A"]];
  } in
  assert (dead_cycle.nullable = []);
  assert (dead_cycle.first = ["A", []; "B", []]);
  assert (dead_cycle.follow = ["A", [End]; "B", [End]]);
  assert (dead_cycle.cells = []);
  let distinct = ok {
    start = "S";
    productions = [p 1 "S" [T "S"]; p 2 "S" [T "End"]; p 3 "S" []];
  } in
  assert (distinct.first = ["S", ["End"; "S"]]);
  assert (List.length distinct.cells = 3);
  let conflict = ok {
    start = "S";
    productions = [p 10 "S" [T "a"]; p 2 "S" [T "a"; T "b"]];
  } in
  assert (conflict.conflicts =
    [{ nonterminal = "S"; lookahead = Terminal "a";
       production_ids = [2; 10] }]);
  let overlapping = ok {
    start = "S";
    productions = [p 1 "S" [N "A"; T "a"];
                   p 2 "A" [T "a"]; p 3 "A" []];
  } in
  assert (overlapping.conflicts =
    [{ nonterminal = "A"; lookahead = Terminal "a";
       production_ids = [2; 3] }]);
  (match analyze {
    start = "Missing";
    productions = [p 1 "S" [N "Undefined"]; p 1 "S" [N "Undefined"]];
  } with
  | Ok _ -> assert false
  | Error errors ->
      assert (List.length errors = 3);
      assert (errors = List.sort_uniq String.compare errors));
  (match analyze { start = "S"; productions = [] } with
  | Error [_] -> ()
  | _ -> assert false);
  print_endline "Test superati."
