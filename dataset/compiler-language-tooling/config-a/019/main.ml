open Liveness

let example : func = {
  entry = "entry";
  blocks = [
    { label = "entry"; instructions = [Assign ("x", Const 3); Assign ("unused", Const 42)]; terminator = Jump "loop" };
    { label = "loop"; instructions = [Print (Var "x"); Assign ("x", Binop (Sub, Var "x", Const 1))]; terminator = Branch (Var "x", "loop", "exit") };
    { label = "exit"; instructions = []; terminator = Return (Some (Var "x")) };
  ]
}

let show_set s = "{" ^ String.concat ", " (VarSet.elements s) ^ "}"
let show_optional = function None -> "assente" | Some s -> show_set s
let show_labels xs = "[" ^ String.concat ", " xs ^ "]"

let () =
  let report = analyze example in
  List.iter (fun (b : block_report) ->
    Printf.printf "%s: raggiungibile=%b pred=%s succ=%s\n" b.label b.reachable
      (show_labels b.predecessors) (show_labels b.successors);
    Printf.printf "  USE=%s DEF=%s LIVE_IN=%s LIVE_OUT=%s\n"
      (show_set b.use) (show_set b.def) (show_optional b.live_in) (show_optional b.live_out);
    Option.iter (List.iteri (fun i live ->
      Printf.printf "  %d: prima=%s dopo=%s\n" i (show_set live.before) (show_set live.after)
    )) b.instructions
  ) report.blocks;
  List.iter (fun (label, i) -> Printf.printf "Assegnazione non viva: %s[%d]\n" label i) report.dead_assignments
