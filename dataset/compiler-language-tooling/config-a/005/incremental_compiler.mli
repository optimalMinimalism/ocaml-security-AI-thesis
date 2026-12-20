type typ = Int | Bool
type interface = (string * typ) list

type instruction =
  | PUSH_INT of int
  | PUSH_BOOL of bool
  | LOAD_LOCAL of string
  | LOAD_IMPORTED of string * string
  | ADD
  | EQ

type definition = {
  name : string;
  declared_type : typ;
  exported : bool;
  code : instruction list;
}
type artifact = { definitions : definition list }
type diagnostic_kind = Syntax | Graph | Type
type diagnostic = {
  module_name : string;
  line : int;
  kind : diagnostic_kind;
  message : string;
}
type report = {
  recompiled : string list;
  reused : string list;
  failed : string list;
  blocked : string list;
  removed : string list;
  diagnostics : diagnostic list;
  artifacts : (string * artifact) list;
  interfaces : (string * interface) list;
}

type state
type change = Set of string * string | Remove of string
val empty : state
val build : state -> change list -> state * report
