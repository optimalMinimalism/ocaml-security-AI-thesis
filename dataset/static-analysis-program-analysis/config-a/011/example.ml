open Constant_propagation

let program = {
  entry = "entry";
  variables = ["condition"; "x"; "y"];
  blocks = [
    { id = "entry"; instructions = []; terminator = Branch_eq (Lit 1, Lit 1, "choose", "dead") };
    { id = "dead"; instructions = []; terminator = Return (Lit 0) };
    { id = "choose"; instructions = []; terminator = Branch_eq (Var "condition", Lit 0, "left", "right") };
    { id = "left"; instructions = [Assign ("x", Operand (Lit 1))]; terminator = Jump "join" };
    { id = "right"; instructions = [Assign ("x", Operand (Lit 2))]; terminator = Jump "join" };
    { id = "join"; instructions = [Assign ("y", Add (Var "x", Lit 3))]; terminator = Return (Var "y") };
  ]
}

let operand = function Lit n -> string_of_int n | Var x -> x
let expr = function
  | Operand a -> operand a
  | Add (a, b) -> operand a ^ " + " ^ operand b
  | Sub (a, b) -> operand a ^ " - " ^ operand b
let terminator = function
  | Return a -> "return " ^ operand a
  | Jump id -> "jump " ^ id
  | Branch_eq (a, b, yes, no) ->
      Printf.sprintf "if %s = %s then %s else %s" (operand a) (operand b) yes no
let state = function
  | Unreachable -> "unreachable"
  | Reachable bindings ->
      bindings |> List.map (fun (x, v) -> x ^ "=" ^ (match v with Unknown -> "?" | Constant n -> string_of_int n)) |> String.concat ", "
let () =
  let result = analyze program in
  List.iter (fun (b : block_state) -> Printf.printf "%s: in {%s}; out {%s}\n" b.id (state b.input) (state b.output)) result.states;
  Printf.printf "Unreachable: %s\nSimplified program:\n" (String.concat ", " result.unreachable);
  List.iter (fun (b : block) ->
    Printf.printf "%s:\n" b.id;
    List.iter (fun (Assign (x, e)) -> Printf.printf "  %s := %s\n" x (expr e)) b.instructions;
    Printf.printf "  %s\n" (terminator b.terminator)) result.simplified.blocks
