type expr = Const of int | Var of string | Binop of binop * expr * expr
and binop = Add | Sub | Mul

type instruction = Assign of string * expr | Eval of expr
type block = { id : string; instructions : instruction list; successors : string list }
type program = { entry : string; parameters : string list; blocks : block list }

type definition = Parameter of string | Assignment of string * int
type block_result = { block : string; incoming : definition list; outgoing : definition list }
type use = { block : string; instruction : int; path : string list; variable : string; definitions : definition list }
type report = { blocks : block_result list; uses : use list }

val analyze : program -> report
val program_of_json : Yojson.Basic.t -> program
val report_to_json : report -> Yojson.Basic.t
