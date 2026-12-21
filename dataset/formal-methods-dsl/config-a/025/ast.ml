type loc = { line : int; column : int }
let loc p = { line = p.Lexing.pos_lnum; column = p.Lexing.pos_cnum - p.Lexing.pos_bol + 1 }

type bound = Neg_inf | Finite of Z.t | Pos_inf
type expr = Int of Z.t | Var of string * loc | Add of expr * expr | Sub of expr * expr
type comparison = Le | Lt | Ge | Gt | Eq
type condition = { variable : string; location : loc; comparison : comparison; constant : Z.t }
type stmt =
  | Assign of string * loc * expr
  | Block of stmt list
  | If of condition * stmt list * stmt list
  | While of string * loc * condition * stmt list
  | Assert of string * loc * condition

type declaration = { name : string; location : loc; lower : bound; upper : bound }
type program = declaration list * stmt list
