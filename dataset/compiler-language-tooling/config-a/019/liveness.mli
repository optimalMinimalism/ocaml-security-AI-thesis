module VarSet : Set.S with type elt = string

type binop = Add | Sub | Mul
type expr = Const of int | Var of string | Binop of binop * expr * expr
type instr = Assign of string * expr | Print of expr
type terminator = Jump of string | Branch of expr * string * string | Return of expr option
type block = { label : string; instructions : instr list; terminator : terminator }
type func = { entry : string; blocks : block list }

type instruction_liveness = { before : VarSet.t; after : VarSet.t }
type block_report = {
  label : string;
  reachable : bool;
  predecessors : string list;
  successors : string list;
  use : VarSet.t;
  def : VarSet.t;
  live_in : VarSet.t option;
  live_out : VarSet.t option;
  instructions : instruction_liveness list option;
}
type report = { blocks : block_report list; dead_assignments : (string * int) list }

(** Raises [Invalid_argument] if the entry or a destination is missing, or a label is duplicated. *)
val analyze : func -> report
