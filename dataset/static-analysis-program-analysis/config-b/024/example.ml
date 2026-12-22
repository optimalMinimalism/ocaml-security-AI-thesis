open Definite_assignment

let program = {
  variables = ["c"; "x"];
  initialized = ["c"];
  entry = "entry";
  blocks = [
    { id = "entry";
      instructions = [];
      terminator = Branch (Var "c", "left", "right") };
    { id = "left";
      instructions = [Assign ("x", Int 1)];
      terminator = Jump "loop" };
    { id = "right";
      instructions = [];
      terminator = Jump "loop" };
    { id = "loop";
      instructions = [Print (Var "x"); Assign ("c", Add (Var "c", Int 1))];
      terminator = Branch (Var "c", "loop", "exit") };
    { id = "exit";
      instructions = [];
      terminator = Return (Some (Var "x")) };
  ];
}

let show_set set =
  "{" ^ String.concat ", " (String_set.elements set) ^ "}"

let () =
  let result = analyze program in
  String_map.iter
    (fun id facts ->
      Printf.printf "%s: IN=%s OUT=%s\n" id
        (show_set facts.assigned_in) (show_set facts.assigned_out))
    result.facts;
  List.iter
    (fun diagnostic ->
      Printf.printf "%s:%d: %s non certamente assegnata\n"
        diagnostic.block diagnostic.position diagnostic.variable)
    result.diagnostics
