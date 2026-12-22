type position = { line : int; column : int }
type expr =
  | Name of string * position
  | Bool of bool
  | Not of expr
  | And of expr * expr
  | Or of expr * expr
  | Imp of expr * expr

type feature = { name : string; position : position }
type rule = { label : string; expression : expr; position : position }
type preference = { feature : string; value : bool; position : position }
type model = {
  features : feature list;
  constraints : rule list;
  defaults : preference list;
}
type diagnostic =
  | Syntax_error of position * string
  | Duplicate_feature of string * position
  | Duplicate_constraint of string * position
  | Duplicate_default of string * position
  | Unknown_feature of string * position
  | Too_many_features of int
