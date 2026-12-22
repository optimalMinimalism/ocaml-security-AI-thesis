open Definite_assignment

let program = {
  declared_variables = ["x"; "y"];
  initially_initialized = ["x"];
  entry = "entry";
  blocks = [
    {
      id = "entry";
      instructions = [];
      terminator = Branch (Var "x", "left", "right");
    };
    {
      id = "left";
      instructions = [Assign ("y", Int 1)];
      terminator = Jump "merge";
    };
    {
      id = "right";
      instructions = [];
      terminator = Jump "merge";
    };
    {
      id = "merge";
      instructions = [Print (Add (Var "y", Var "y"))];
      terminator = Branch (Var "x", "body", "exit");
    };
    {
      id = "body";
      instructions = [Assign ("x", Add (Var "x", Int 1))];
      terminator = Jump "merge";
    };
    {
      id = "exit";
      instructions = [];
      terminator = Return (Some (Var "y"));
    };
    {
      id = "unreachable";
      instructions = [Print (Var "y")];
      terminator = Return None;
    };
  ];
}

let format_set set =
  "{" ^ String.concat ", " (String_set.elements set) ^ "}"

let () =
  let result = analyze program in
  Printf.printf "Raggiungibili: %s\n" (format_set result.reachable);
  String_map.iter
    (fun id facts ->
      Printf.printf "%s: IN=%s OUT=%s\n"
        id (format_set facts.in_set) (format_set facts.out_set))
    result.facts;
  print_endline "Diagnostiche:";
  List.iter
    (fun (diagnostic : diagnostic) ->
      Printf.printf "%s:%d: %s non certamente assegnata\n"
        diagnostic.block diagnostic.position diagnostic.variable)
    result.diagnostics
