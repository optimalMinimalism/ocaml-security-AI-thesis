open Definite_assignment

let program = {
  variables = ["condition"; "x"];
  initialized = ["condition"];
  entry = "entry";
  blocks = [
    { id = "entry"; instructions = [];
      terminator = Branch (Var "condition", "assign", "skip") };
    { id = "assign"; instructions = [Assign ("x", Int 1)];
      terminator = Jump "join" };
    { id = "skip"; instructions = []; terminator = Jump "join" };
    { id = "join"; instructions = [Print (Add (Var "x", Var "x"))];
      terminator = Branch (Var "condition", "entry", "exit") };
    { id = "exit"; instructions = []; terminator = Return (Some (Var "x")) };
  ];
}

let show_set set =
  "{" ^ String.concat ", " (StringSet.elements set) ^ "}"

let () =
  let result = analyze program in
  StringMap.iter
    (fun id sets ->
      Printf.printf "%s: IN=%s OUT=%s\n" id
        (show_set sets.in_set) (show_set sets.out_set))
    result.block_sets;
  List.iter
    (fun diagnostic ->
      Printf.printf "diagnostic: block=%s position=%d variable=%s\n"
        diagnostic.block diagnostic.position diagnostic.variable)
    result.diagnostics
