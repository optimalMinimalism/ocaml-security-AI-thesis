type loc = int * int

type expr = Const of Z.t | Var of string * loc | Add of expr * expr | Sub of expr * expr
type op = Le | Lt | Ge | Gt | Eq
type cond = string * loc * op * Z.t
type bound = Neg_inf | Finite of Z.t | Pos_inf
type stmt = Assign of string * loc * expr | Block of stmt list | If of cond * stmt * stmt | While of string * loc * cond * stmt | Assert of string * loc * cond
type decl = string * loc * bound * bound
type program = decl list * stmt list
