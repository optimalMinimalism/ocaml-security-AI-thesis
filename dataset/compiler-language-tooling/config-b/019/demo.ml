open Liveness

let example : func = {
  entry = "entry";
  blocks = [
    { label = "entry";
      instructions = [Assign ("x", Const 3); Assign ("unused", Const 42)];
      terminator = Jump "loop" };
    { label = "loop";
      instructions = [Print (Var "x"); Assign ("x", Binop (Sub, Var "x", Const 1))];
      terminator = Branch (Var "x", "loop", "exit") };
    { label = "exit"; instructions = []; terminator = Return (Some (Var "x")) };
    { label = "unreachable"; instructions = [Print (Var "z")]; terminator = Return None };
  ];
}

let set_string set = "{" ^ String.concat ", " (VarSet.elements set) ^ "}"
let option_set = function None -> "assente" | Some set -> set_string set
let labels xs = "[" ^ String.concat ", " xs ^ "]"

let () =
  let report = analyze example in
  List.iter
    (fun (block : block_report) ->
      Printf.printf "%s: raggiungibile=%b pred=%s succ=%s\n"
        block.label block.reachable (labels block.predecessors) (labels block.successors);
      Printf.printf "  USE=%s DEF=%s LIVE_IN=%s LIVE_OUT=%s\n"
        (set_string block.use) (set_string block.def)
        (option_set block.live_in) (option_set block.live_out);
      match block.instruction_liveness with
      | None -> Printf.printf "  liveness istruzioni: assente\n"
      | Some states ->
          List.iter
            (fun (state : instruction_liveness) ->
              Printf.printf "  #%d prima=%s dopo=%s\n" state.index
                (set_string state.live_before) (set_string state.live_after))
            states)
    report.blocks;
  Printf.printf "Assegnazioni con risultato non vivo:\n";
  List.iter (fun (label, index) -> Printf.printf "  %s #%d\n" label index)
    report.dead_assignments
