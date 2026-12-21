type location = { line : int; column : int }

type bound = Neg_inf | Finite of Z.t | Pos_inf

type expr =
  | Const of Z.t
  | Var of string * location
  | Add of expr * expr
  | Sub of expr * expr

type comparison = Le | Lt | Ge | Gt | Eq

type condition = { variable : string; location : location; op : comparison; constant : Z.t }

type stmt =
  | Assign of string * location * expr
  | Block of stmt list
  | If of condition * stmt list * stmt list
  | While of string * location * condition * stmt list
  | Assert of string * location * condition

type declaration = { name : string; location : location; lower : bound; upper : bound }
type program = { declarations : declaration list; statements : stmt list }
