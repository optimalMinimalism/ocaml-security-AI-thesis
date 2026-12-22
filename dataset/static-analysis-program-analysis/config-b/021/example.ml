open Constant_propagation

let program = {
  entry = "entry";
  variables = ["flag"; "p"; "x"; "y"];
  blocks = [
    { id = "entry";
      instructions = [Assign ("flag", Operand (Lit 1))];
      terminator = Branch_eq (Var "flag", Lit 1, "dispatch", "dead") };
    { id = "dispatch";
      instructions = [];
      terminator = Branch_eq (Var "p", Lit 0, "ten", "twenty") };
    { id = "ten";
      instructions = [Assign ("x", Operand (Lit 10))];
      terminator = Jump "merge" };
    { id = "twenty";
      instructions = [Assign ("x", Operand (Lit 20))];
      terminator = Jump "merge" };
    { id = "merge";
      instructions = [Assign ("y", Add (Var "x", Lit 4))];
      terminator = Return (Var "y") };
    { id = "dead";
      instructions = [Assign ("x", Operand (Lit 99))];
      terminator = Jump "merge" };
  ];
}

let string_of_value = function
  | Unknown -> "?"
  | Constant n -> string_of_int n

let string_of_state = function
  | Unreachable -> "irraggiungibile"
  | Reachable env ->
      let bindings =
        String_map.bindings env
        |> List.map (fun (name, value) -> name ^ "=" ^ string_of_value value)
      in
      "{" ^ String.concat ", " bindings ^ "}"

let string_of_operand = function
  | Lit n -> string_of_int n
  | Var name -> name

let string_of_expr = function
  | Operand operand -> string_of_operand operand
  | Add (a, b) -> string_of_operand a ^ " + " ^ string_of_operand b
  | Sub (a, b) -> string_of_operand a ^ " - " ^ string_of_operand b

let print_terminator = function
  | Return operand -> Printf.printf "  return %s\n" (string_of_operand operand)
  | Jump target -> Printf.printf "  jump %s\n" target
  | Branch_eq (a, b, yes, no) ->
      Printf.printf "  if %s = %s then %s else %s\n"
        (string_of_operand a) (string_of_operand b) yes no

let () =
  let result = analyze program in
  print_endline "Stati:";
  List.iter
    (fun s ->
      Printf.printf "%s\n  IN  %s\n  OUT %s\n"
        s.block_id (string_of_state s.in_state) (string_of_state s.out_state))
    result.states;
  Printf.printf "\nBlocchi irraggiungibili: %s\n"
    (String.concat ", " result.unreachable_blocks);
  print_endline "\nProgramma semplificato:";
  List.iter
    (fun b ->
      Printf.printf "%s:\n" b.id;
      List.iter
        (fun (Assign (name, expression)) ->
          Printf.printf "  %s := %s\n" name (string_of_expr expression))
        b.instructions;
      print_terminator b.terminator)
    result.simplified.blocks
