open Constant_propagation

let program =
  { entry = "entry";
    variables = ["flag"; "seed"; "five"; "x"; "y"];
    blocks =
      [ { id = "entry";
          instructions =
            [ Assign ("seed", Operand (Lit 4));
              Assign ("five", Add (Var "seed", Lit 1)) ];
          terminator = Branch_eq (Var "five", Lit 5, "split", "dead") };
        { id = "split";
          instructions = [];
          terminator = Branch_eq (Var "flag", Lit 0, "left", "right") };
        { id = "left";
          instructions = [Assign ("x", Operand (Lit 10))];
          terminator = Jump "merge" };
        { id = "right";
          instructions = [Assign ("x", Operand (Lit 20))];
          terminator = Jump "merge" };
        { id = "merge";
          instructions = [Assign ("y", Add (Var "x", Lit 1))];
          terminator = Return (Var "y") };
        { id = "dead";
          instructions = [];
          terminator = Return (Lit (-1)) } ] }

let string_of_value = function
  | Constant n -> string_of_int n
  | Unknown -> "?"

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
  | Operand a -> string_of_operand a
  | Add (a, b) -> string_of_operand a ^ " + " ^ string_of_operand b
  | Sub (a, b) -> string_of_operand a ^ " - " ^ string_of_operand b

let string_of_terminator = function
  | Return a -> "return " ^ string_of_operand a
  | Jump target -> "jump " ^ target
  | Branch_eq (a, b, yes, no) ->
      Printf.sprintf "if %s = %s then %s else %s"
        (string_of_operand a) (string_of_operand b) yes no

let () =
  let result = analyze program in
  List.iter
    (fun state ->
      Printf.printf "%s\n  IN  %s\n  OUT %s\n"
        state.block_id
        (string_of_state state.input)
        (string_of_state state.output))
    result.states;
  Printf.printf "\nBlocchi irraggiungibili: %s\n"
    (String.concat ", " result.unreachable);
  Printf.printf "\nProgramma semplificato (ingresso: %s):\n"
    result.simplified.entry;
  List.iter
    (fun block ->
      Printf.printf "%s:\n" block.id;
      List.iter
        (fun (Assign (name, expression)) ->
          Printf.printf "  %s := %s\n" name (string_of_expr expression))
        block.instructions;
      Printf.printf "  %s\n" (string_of_terminator block.terminator))
    result.simplified.blocks
