type binop = Add | Sub | Mul

type expr =
  | Const of int
  | Var of string
  | Binop of binop * expr * expr

type instruction = Assign of string * expr | Eval of expr

type block = {
  id : string;
  instructions : instruction list;
  successors : string list;
}

type program = {
  entry : string;
  parameters : string list;
  blocks : block list;
}

type definition = Parameter of string | Assignment of string * int

type block_result = {
  block : string;
  incoming : definition list;
  outgoing : definition list;
}

type use = {
  block : string;
  instruction : int;
  path : string list;
  variable : string;
  definitions : definition list;
}

type report = { blocks : block_result list; uses : use list }

(** Analyze reachable blocks. Raises [Invalid_argument] for duplicate block IDs,
    missing entry or successor blocks, or duplicate parameters. Results are
    deterministic; definitions are ordered by their constructors and payloads. *)
val analyze : program -> report
