type typ =
  | Int
  | Bool
  | Param of string
  | Product of typ list
  | List of typ
  | Arrow of typ * typ
  | Alias of string * typ list

type declaration = { name : string; params : string list; body : typ }

type error =
  | Unknown_alias of string
  | Wrong_arity of { name : string; expected : int; actual : int }
  | Unbound_parameter of string
  | Cycle of string list

type diagnostic = { error : error; chain : string list }

val normalize :
  declaration list -> typ list -> diagnostic list * (typ, diagnostic) result list
