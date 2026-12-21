type expr = { id : int; node : node }
and node =
  | Int of int
  | Var of string
  | Add of expr * expr
  | Fun of string * expr
  | Apply of expr * expr
  | Let of string * expr * expr

type error =
  | Selection_absent
  | Invalid_name of string
  | Scope_conflict of int list

val rename : expr -> binder_id:int -> new_name:string -> (expr * int list, error) result
