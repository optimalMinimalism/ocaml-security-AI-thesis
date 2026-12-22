open Machine
open Debugger

let program = [
  { name = "main"; params = []; body = [|
      Call ("answer", "double", [Int 3]);
      Emit (Var "answer");
      Return (Var "answer")
    |] };
  { name = "double"; params = ["x"]; body = [|
      Return (Mul (Var "x", Int 2))
    |] }
]

let () =
  let session = create ~limit:100 program ~entry:"main" ~arguments:[] in
  let commands = [
    Add_breakpoint { function_name = "double"; index = 0;
                     condition = Some (Lt (Int 2, Var "x")) };
    Continue;
    Step_out;
    Step_into;
    Back;
    Back;
    Set_local ("x", 5);
    Continue;
    Continue
  ] in
  let session = List.fold_left (fun s c -> fst (execute_command s c)) session commands in
  print_endline (transcript session)
