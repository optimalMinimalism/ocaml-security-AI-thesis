open Constant_propagation

let show_operand = function Lit n -> string_of_int n | Var name -> name
let show_expr = function
  | Operand x -> show_operand x
  | Add (x, y) -> show_operand x ^ " + " ^ show_operand y
  | Sub (x, y) -> show_operand x ^ " - " ^ show_operand y
let show_state = function
  | Unreachable -> "unreachable"
  | Reachable env ->
      let items = List.map (fun (name, value) ->
        name ^ "=" ^ (match value with Unknown -> "?" | Constant n -> string_of_int n)
      ) env in
      "{" ^ String.concat ", " items ^ "}"
let show_terminator = function
  | Return x -> "return " ^ show_operand x
  | Jump target -> "jump " ^ target
  | Branch_eq (x, y, yes, no) ->
      "if " ^ show_operand x ^ " = " ^ show_operand y ^ " then " ^ yes ^ " else " ^ no

let program = {
  entry = "entry";
  variables = ["condition"; "x"; "y"];
  blocks = [
    { id = "entry"; instructions = [Assign ("x", Operand (Lit 1))];
      terminator = Branch_eq (Var "x", Lit 1, "choose", "dead") };
    { id = "dead"; instructions = []; terminator = Return (Lit 0) };
    { id = "choose"; instructions = [];
      terminator = Branch_eq (Var "condition", Lit 0, "left", "right") };
    { id = "left"; instructions = [Assign ("x", Operand (Lit 2))];
      terminator = Jump "merge" };
    { id = "right"; instructions = [Assign ("x", Operand (Lit 3))];
      terminator = Jump "merge" };
    { id = "merge"; instructions = [Assign ("y", Add (Var "x", Lit 1))];
      terminator = Return (Var "y") };
  ];
}

let () =
  let result = analyze program in
  List.iter (fun s ->
    Printf.printf "%s: in %s; out %s\n" s.block_id (show_state s.input) (show_state s.output)
  ) result.states;
  Printf.printf "Unreachable: %s\n\nSimplified program:\n" (String.concat ", " result.unreachable);
  List.iter (fun b ->
    Printf.printf "%s:\n" b.id;
    List.iter (fun (Assign (name, expr)) ->
      Printf.printf "  %s := %s\n" name (show_expr expr)
    ) b.instructions;
    Printf.printf "  %s\n" (show_terminator b.terminator)
  ) result.simplified.blocks
