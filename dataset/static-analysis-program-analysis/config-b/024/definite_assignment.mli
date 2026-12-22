module String_set : Set.S with type elt = string
module String_map : Map.S with type key = string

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
  variables : string list;
  initialized : string list;
  entry : string;
  blocks : block list;
}

type block_facts = {
  assigned_in : String_set.t;
  assigned_out : String_set.t;
}

type diagnostic = {
  variable : string;
  block : string;
  position : int;
}

type analysis_result = {
  reachable : String_set.t;
  facts : block_facts String_map.t;
  diagnostics : diagnostic list;
}

(** [analyze p] computes definite assignment for reachable blocks only.
    The entry has an additional external predecessor contributing exactly
    [p.initialized], even when the entry has incoming graph edges.

    Positions are zero-based; the terminator position equals the number of
    instructions. Diagnostics are unique per block, position and variable,
    and ordered lexicographically by block, then position, then variable.

    Preconditions: block identifiers are unique, the entry and all targets
    exist, all referenced variables are declared, and initialized variables
    are declared. Conditions are not evaluated. *)
val analyze : program -> analysis_result
