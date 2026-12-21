type operand = Lit of int | Var of string

type expr =
  | Operand of operand
  | Add of operand * operand
  | Sub of operand * operand

type instruction = Assign of string * expr

type terminator =
  | Return of operand
  | Jump of string
   | Branch_eq of operand * operand * string * string

type block = {
  id : string;
  instructions : instruction list;
  terminator : terminator;
}

type program = {
  entry : string;
  variables : string list;
  blocks : block list;
}

type value = Unknown | Constant of int

type environment = (string * value) list

type state = Unreachable | Reachable of environment

type block_state = {
  block_id : string;
  input : state;
  output : state;
}

type result = {
  states : block_state list;
  unreachable : string list;
  simplified : program;
}

(** [analyze p] computes a fixed point and rewrites reachable blocks.
    Variables occurring in the program must be listed in [p.variables].
    Block identifiers and variable names must be unique in their lists;
    the entry and all successor identifiers must identify blocks.
    Invalid programs raise [Invalid_argument]. States and environments retain
    the order of the input block and variable lists. *)
val analyze : program -> result
