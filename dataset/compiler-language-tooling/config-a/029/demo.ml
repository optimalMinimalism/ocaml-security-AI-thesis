open Liveness

let example : func = {
  entry = "entry";
  blocks = [
    {
      label = "entry";
      instructions = [Assign ("n", Const 3)];
      terminator = Jump "loop";
    };
    {
      label = "loop";
      instructions = [];
      terminator = Branch (Var "n", "body", "exit");
    };
    {
      label = "body";
      instructions = [
        Assign ("unused", Binop (Mul, Var "n", Const 2));
        Print (Var "n");
        Assign ("n", Binop (Sub, Var "n", Const 1));
      ];
      terminator = Jump "loop";
    };
    {
      label = "exit";
      instructions = [];
      terminator = Return (Some (Var "n"));
    };
    {
      label = "unreachable";
      instructions = [Assign ("x", Binop (Add, Var "x", Const 1))];
      terminator = Return (Some (Var "x"));
    };
  ];
}

let show_set set =
  "{" ^ String.concat ", " (VarSet.elements set) ^ "}"

let show_names names = "[" ^ String.concat ", " names ^ "]"

let print_block (block : block_report) =
  Printf.printf "Blocco %s (raggiungibile: %b)\n" block.name block.reachable;
  Printf.printf "  predecessori=%s successori=%s\n"
    (show_names block.predecessors) (show_names block.successors);
  Printf.printf "  USE=%s DEF=%s\n" (show_set block.use) (show_set block.def);
  match block.liveness with
  | None -> Printf.printf "  LIVE_IN=assente LIVE_OUT=assente\n"
  | Some live ->
      Printf.printf "  LIVE_IN=%s LIVE_OUT=%s\n"
        (show_set live.live_in) (show_set live.live_out);
      List.iter
        (fun (instruction : instruction_liveness) ->
          Printf.printf "  istruzione %d: prima=%s dopo=%s\n"
            instruction.index (show_set instruction.before)
            (show_set instruction.after))
        live.instruction_liveness

let () =
  let report = analyze example in
  List.iter print_block report.blocks;
  print_endline "Assegnazioni con risultato non vivo:";
  List.iter
    (fun (assignment : dead_assignment) ->
      Printf.printf "  %s:%d (%s)\n"
        assignment.block assignment.index assignment.destination)
    report.dead_assignments
