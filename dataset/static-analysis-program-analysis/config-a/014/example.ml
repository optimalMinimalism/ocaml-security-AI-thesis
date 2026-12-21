open Definite_assignment

let program = {
  variables = ["condition"; "x"];
  initialized = ["condition"];
  entry = "entry";
  blocks = [
    { id = "entry"; instructions = []; terminator = Branch (Var "condition", "assigned", "skip") };
    { id = "assigned"; instructions = [Assign ("x", Int 1)]; terminator = Jump "loop" };
    { id = "skip"; instructions = []; terminator = Jump "loop" };
    { id = "loop"; instructions = [Print (Var "x")]; terminator = Branch (Var "condition", "loop", "exit") };
    { id = "exit"; instructions = []; terminator = Return (Some (Var "x")) };
  ];
}

let show_set s = "{" ^ String.concat ", " (String_set.elements s) ^ "}"

let () =
  let result = analyze program in
  String_map.iter (fun id state ->
    Printf.printf "%s: in=%s out=%s\n" id (show_set state.in_set) (show_set state.out_set)
  ) result.states;
  List.iter (fun d ->
    Printf.printf "diagnostic: block=%s position=%d variable=%s\n" d.block d.position d.variable
  ) result.diagnostics
