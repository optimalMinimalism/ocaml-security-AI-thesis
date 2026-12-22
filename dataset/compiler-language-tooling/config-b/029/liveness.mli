module VarSet : Set.S with type elt = string

type binop = Add | Sub | Mul

type expr =
  | Const of int
  | Var of string
  | Binop of binop * expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  name : string;
  instructions : instruction list;
  terminator : terminator;
}

type func = {
  entry : string;
  blocks : block list;
}

type instruction_liveness = {
  index : int;
  live_before : VarSet.t;
  live_after : VarSet.t;
}

type block_liveness = {
  live_in : VarSet.t;
  live_out : VarSet.t;
  instructions : instruction_liveness list;
}

type block_report = {
  name : string;
  reachable : bool;
  predecessors : string list;
  successors : string list;
  use : VarSet.t;
  def : VarSet.t;
  liveness : block_liveness option;
}

type dead_assignment = {
  block : string;
  index : int;
}

type report = {
  blocks : block_report list;
  dead_assignments : dead_assignment list;
}

(** Analyze reachable blocks to a least fixed point. Unreachable blocks retain
    their CFG and USE/DEF information, but have [liveness = None]. Blocks and
    dead assignments follow input order; instruction indices start at zero.
    Raises [Invalid_argument] for duplicate blocks, an unknown entry, or an
    unknown jump target. *)
val analyze : func -> report

(** Print variables lexicographically and blocks in input order. *)
val pp_report : Format.formatter -> report -> unit
