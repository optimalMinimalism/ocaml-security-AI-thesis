type node_id = int
type symbol_id = int

type name = Simple of string | Qualified of string * string

type expr = { id : node_id; desc : expr_desc }
and expr_desc =
  | Literal of int
  | Ref of name
  | Pair of expr * expr
  | Let of string * expr * expr

type declaration = { id : node_id; name : string; exported : bool; value : expr }
type import = { id : node_id; module_name : string; alias : string }
type opened = { id : node_id; alias : string }
type modul = {
  id : node_id;
  name : string;
  imports : import list;
  opens : opened list;
  declarations : declaration list;
}

type linked_expr = { id : node_id; desc : linked_expr_desc }
and linked_expr_desc =
  | LLiteral of int
  | LRef of symbol_id
  | LPair of linked_expr * linked_expr
  | LLet of string * symbol_id * linked_expr * linked_expr

type linked_declaration = {
  id : node_id;
  name : string;
  exported : bool;
  symbol : symbol_id;
  value : linked_expr;
}
type linked_module = { source : modul; declarations : linked_declaration list }

type diagnostic_kind =
  | Duplicate_module of string
  | Duplicate_declaration of string
  | Duplicate_alias of string
  | Unknown_module of string
  | Unknown_open_alias of string
  | Unknown_qualifier of string
  | Unresolved_name of string
  | Not_exported of string * string
  | Ambiguous_name of string * string list

type diagnostic = { node : node_id; kind : diagnostic_kind }
type dependency = { from_module : string; to_module : string; import_node : node_id }
type component = { modules : string list; cyclic : bool; self_loops : string list }
type outcome = Linked of linked_module list | Errors of diagnostic list
type report = { outcome : outcome; graph : dependency list; components : component list }

val resolve : modul list -> report
