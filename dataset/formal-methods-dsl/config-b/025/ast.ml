type location = { line : int; column : int }

let location p =
  { line = p.Lexing.pos_lnum;
    column = p.Lexing.pos_cnum - p.Lexing.pos_bol + 1 }

exception Error of location * string

let error p message = raise (Error (p, message))

type name = string * location

type bound = Neg_inf | Finite of Z.t | Pos_inf

type expr =
  | Const of Z.t
  | Var of name
  | Add of expr * expr
  | Sub of expr * expr
  | Neg of expr

type comparison = Le | Lt | Ge | Gt | Eq

type condition = name * comparison * Z.t

type statement =
  | Assign of name * expr
  | Block of statement list
  | If of condition * statement list * statement list
  | While of name * condition * statement list
  | Assert of name * condition

type declaration = name * bound * bound

type program = declaration list * statement list
