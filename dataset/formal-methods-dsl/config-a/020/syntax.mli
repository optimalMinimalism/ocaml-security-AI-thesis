type expr = Var of string | Bool of bool | Not of expr | And of expr * expr | Or of expr * expr | Imp of expr * expr

type model = { features : string list; constraints : (string * expr) list; defaults : (string * bool) list }
type diagnostic = Syntax_error of int * int * string | Reference_error of string | Duplicate of string | Too_many_features
