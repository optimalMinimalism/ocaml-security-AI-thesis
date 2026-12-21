module String_set : Set.S with type elt = string
module String_map : Map.S with type key = string

type expr = Int of int | Var of string | Add of expr * expr | Mul of expr * expr
type instruction = Assign of string * expr | Print of expr
type terminator = Jump of string | Branch of expr * string * string | Return of expr option
type block = { id : string; instructions : instruction list; terminator : terminator }
type program = {
  blocks : block list;
  entry : string;
  variables : string list;
  initialized : string list;
}
type block_state = { in_set : String_set.t; out_set : String_set.t }
type diagnostic = { variable : string; block : string; position : int }
type analysis_result = { states : block_state String_map.t; diagnostics : diagnostic list }

(** States contain only reachable blocks. Diagnostics are sorted by block,
    zero-based position, then variable, with duplicates at a position removed.
    The terminator's position is the number of instructions in its block.
    Program identifiers and references must satisfy the input assumptions. *)
val analyze : program -> analysis_result
