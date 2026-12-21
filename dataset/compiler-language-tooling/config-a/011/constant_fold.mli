type span = { start_offset : int; end_offset : int }

type expr = { span : span; desc : expr_desc }
and expr_desc =
  | Int of int64
  | Bool of bool
  | Var of string
  | Add of expr * expr
  | Sub of expr * expr
  | Mul of expr * expr
  | Div of expr * expr
  | Eq of expr * expr
  | Lt of expr * expr
  | Not of expr
  | If of expr * expr * expr

type diagnostic = { span : span; message : string }
type result = { expr : expr; substitutions : int; diagnostics : diagnostic list }

val fold : expr -> result
