open Machine
open Debugger

let program = [
  { name = "main"; params = []; body = [| Call ("r", "double", [Int 2]); Emit (Var "r"); Return (Int 0) |] };
  { name = "double"; params = ["x"]; body = [| Set ("y", Mul (Var "x", Int 2)); Return (Var "y") |] }
]

let commands = [
  Add_breakpoint { func = "double"; pc = 1; condition = Some (Eq (Var "y", Int 4)) };
  Continue; Step_into; Back; Set_variable ("y", 9); Continue
]

let () =
  let session = Debugger.create program "main" [] in
  List.iter (fun command ->
    let view = execute_command session ~limit:100 command in
    Printf.printf "> %s\n%s\n" (string_of_command command) (string_of_view view)) commands
