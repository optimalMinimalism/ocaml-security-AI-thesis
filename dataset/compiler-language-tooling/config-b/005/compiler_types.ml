type typ = Int | Bool

type diagnostic = {
  module_name : string;
  line : int;
  message : string;
}

type interface = (string * typ) list

(* Integer literals remain decimal strings: no machine-integer limit is imposed. *)
type instruction =
  | PUSH_INT of string
  | PUSH_BOOL of bool
  | LOAD_LOCAL of string
  | LOAD_IMPORTED of string * string
  | ADD
  | EQ

type definition = {
  name : string;
  typ : typ;
  exported : bool;
  code : instruction list;
}

type artifact = {
  module_name : string;
  definitions : definition list;
  interface : interface;
}

type report = {
  recompiled : string list;
  reused : string list;
  blocked : string list;
  failed : string list;
  removed : string list;
  diagnostics : diagnostic list;
  artifacts : artifact list;
}

module Names = Map.Make (String)
module Name_set = Set.Make (String)

let diagnostic module_name line message = { module_name; line; message }

let compare_diagnostic a b =
  let c = String.compare a.module_name b.module_name in
  if c <> 0 then c
  else
    let c = Int.compare a.line b.line in
    if c <> 0 then c else String.compare a.message b.message
