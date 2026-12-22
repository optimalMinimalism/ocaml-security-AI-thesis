type position = { line : int; column : int }
type diagnostic = {
  position : position option;
  name : string option;
  message : string;
}
type expr =
  | Var of string * position
  | Bool of bool
  | Not of expr
  | And of expr * expr
  | Or of expr * expr
  | Implies of expr * expr

type feature = { name : string; at : position }
type constraint_decl = { label : string; at : position; expression : expr }
type default_decl = { name : string; at : position; value : bool }
type model = {
  features : feature list;
  constraints : constraint_decl list;
  defaults : default_decl list;
}
