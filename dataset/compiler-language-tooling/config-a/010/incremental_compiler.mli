type typ = Int | Bool

type diagnostic = { module_name : string; line : int; message : string }
type interface = (string * typ) list

type instruction =
  | PUSH_INT of string
  | PUSH_BOOL of bool
  | LOAD_LOCAL of string
  | LOAD_IMPORTED of string * string
  | ADD
  | EQ

type definition = { name : string; instructions : instruction list }
type artifact = { interface : interface; definitions : definition list }

type report = {
  recompiled : string list;
  reused : string list;
  blocked : string list;
  failed : string list;
  removed : string list;
  diagnostics : diagnostic list;
  artifacts : (string * artifact) list;
}

type state
type change = Set of string * string | Remove of string
val empty : state
val build : state -> change list -> state * report
