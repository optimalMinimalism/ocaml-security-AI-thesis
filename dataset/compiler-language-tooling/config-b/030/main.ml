open Machine
open Debugger

let program = [
  { name = "main"; params = []; body = [|
      Call ("result", "double", [Int 3]);
      Emit (Var "result");
      Return (Var "result")
    |] };
  { name = "double"; params = ["x"]; body = [|
      Set ("x", Mul (Var "x", Int 2));
      Return (Var "x")
    |] }
]

let () =
  let session = create program "main" [] in
  let commands = [
    Add_breakpoint { function_name = "double"; index = 1;
                     condition = Some (Eq (Var "x", Int 6)) };
    Advance (Continue, 20);
    Advance (Continue, 20);
    Back;
    Back;
    Back;
    Set_local ("x", 9);
    Advance (Continue, 20)
  ] in
  List.iter (fun command -> ignore (execute_command session command)) commands;
  print_endline (transcript session)
