(** Immutable, in-memory compiler states. No file I/O or global mutable cache. *)
type state

type change = Set of string * string | Remove of string

type typ = Compiler_types.typ = Int | Bool

type diagnostic = Compiler_types.diagnostic = {
  module_name : string;
  line : int;
  message : string;
}

type interface = (string * typ) list

(** PUSH_INT stores the original non-negative decimal literal, avoiding overflow. *)
type instruction = Compiler_types.instruction =
  | PUSH_INT of string
  | PUSH_BOOL of bool
  | LOAD_LOCAL of string
  | LOAD_IMPORTED of string * string
  | ADD
  | EQ

type definition = Compiler_types.definition = {
  name : string;
  typ : typ;
  exported : bool;
  code : instruction list;
}

type artifact = Compiler_types.artifact = {
  module_name : string;
  definitions : definition list;
  interface : interface;
}

type report = Compiler_types.report = {
  recompiled : string list;
  reused : string list;
  blocked : string list;
  failed : string list;
  removed : string list;
  diagnostics : diagnostic list;
  artifacts : artifact list;
}

val empty : state

(** Changes are applied in order. Categories partition the current modules:
    [recompiled] means newly generated valid artifacts; [reused] means reused
    valid artifacts. Own errors take precedence over dependency blocking.
    [removed] is the difference between previous and current source-name sets.
    All name lists and artifacts are lexicographically sorted. Diagnostics are
    sorted by module, line, and message. Whole-module diagnostics use line 0. *)
val build : state -> change list -> state * report
