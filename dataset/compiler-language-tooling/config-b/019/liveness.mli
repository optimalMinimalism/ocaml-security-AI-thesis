module VarSet : Set.S with type elt = string

type binop = Add | Sub | Mul
type expr = Const of int | Var of string | Binop of binop * expr * expr
type instruction = Assign of string * expr | Print of expr
type terminator = Jump of string | Branch of expr * string * string | Return of expr option

type block = {
  label : string;
  instructions : instruction list;
  terminator : terminator;
}

type func = { entry : string; blocks : block list }

type instruction_liveness = {
  index : int;
  live_before : VarSet.t;
  live_after : VarSet.t;
}

type block_report = {
  label : string;
  reachable : bool;
  predecessors : string list;
  successors : string list;
  use : VarSet.t;
  def : VarSet.t;
  live_in : VarSet.t option;
  live_out : VarSet.t option;
  instruction_liveness : instruction_liveness list option;
}

type report = {
  blocks : block_report list;
  dead_assignments : (string * int) list;
}

(** Blocks and predecessor lists follow input order. Successors follow terminator
    order, with duplicate edges removed. Dead assignments follow block and
    instruction order. Unreachable blocks have no liveness results. *)
val analyze : func -> report
