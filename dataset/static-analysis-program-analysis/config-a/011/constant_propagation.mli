type operand = Lit of int | Var of string
type expr = Operand of operand | Add of operand * operand | Sub of operand * operand
type instruction = Assign of string * expr
type terminator = Return of operand | Jump of string | Branch_eq of operand * operand * string * string
type block = { id : string; instructions : instruction list; terminator : terminator }
type program = { entry : string; variables : string list; blocks : block list }

type value = Unknown | Constant of int
type state = Unreachable | Reachable of (string * value) list
type block_state = { id : string; input : state; output : state }
type result = { states : block_state list; unreachable : string list; simplified : program }

(** [analyze p] computes a fixed point and rewrites [p]. Variables mentioned
    in the program but omitted from [p.variables] are also tracked. *)
val analyze : program -> result
