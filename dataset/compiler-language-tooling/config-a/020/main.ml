open Machine
open Debugger
let program = { functions = [
  { name = "main"; params = []; body = [| Call ("r", "double", [Int 2]); Emit (Var "r"); Return (Int 0) |] };
  { name = "double"; params = ["x"]; body = [| Set ("y", Mul (Var "x", Int 2)); Return (Var "y") |] }
]; entry = "main"; args = [] }
let () =
  let s = Debugger.create program in
  let run label command = Printf.printf "%s: %s\n" label (format_view (execute_command s ~limit:100 command)) in
  run "break" (Add_breakpoint { func = "double"; pc = 1; condition = Some (Eq (Var "y", Int 4)) });
  run "continue" Continue;
  run "step" Step_into;
  run "back" Back;
  run "set y" (Set_variable ("y", 9));
  run "continue" Continue
