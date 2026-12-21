(** Definite-assignment analysis for a control-flow graph.

    Block identifiers and declared variable names must be unique. The entry
    block and all referenced blocks and variables must exist. [initialized]
    must be a subset of [variables]. The analysis assumes these preconditions. *)

module StringSet : Set.S with type elt = string
module StringMap : Map.S with type key = string

type expr =
  | Int of int
  | Var of string
  | Add of expr * expr
  | Mul of expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  id : string;
  instructions : instruction list;
  terminator : terminator;
}

type program = {
  blocks : block list;
  entry : string;
  variables : string list;
  initialized : string list;
}

type block_sets = {
  in_set : StringSet.t;
  out_set : StringSet.t;
}

type diagnostic = {
  variable : string;
  block : string;
  position : int;
}

type analysis_result = {
  (** Only reachable blocks are present. *)
  block_sets : block_sets StringMap.t;
  (** Sorted by block identifier, position, then variable. A variable is
      reported at most once at each position. The terminator position is the
      number of instructions in its block. *)
  diagnostics : diagnostic list;
}

val analyze : program -> analysis_result
