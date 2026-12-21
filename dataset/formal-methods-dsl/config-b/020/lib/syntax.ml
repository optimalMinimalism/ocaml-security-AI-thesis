type position = { line : int; column : int }
type expr = Var of string | Bool of bool | Not of expr | And of expr * expr | Or of expr * expr | Imp of expr * expr
type model = { features : string list; constraints : (string * expr) list; defaults : (string * bool) list }
type diagnostic = Syntax_error of position * string | Reference_error of string | Duplicate_feature of string | Duplicate_constraint of string | Duplicate_default of string | Too_many_features
