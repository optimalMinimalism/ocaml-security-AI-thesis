type node_id = int
type symbol_id = int

type name = Simple of string | Qualified of string * string

module Ast : sig
  type expr = { id : node_id; desc : expr_desc }
  and expr_desc =
    | Literal of int
    | Ref of name
    | Pair of expr * expr
    | Let of string * expr * expr

  type declaration = {
    id : node_id;
    name : string;
    exported : bool;
    value : expr;
  }

  type import = { id : node_id; module_name : string; alias : string }
  type opening = { id : node_id; alias : string }
  type module_ = {
    id : node_id;
    name : string;
    imports : import list;
    opens : opening list;
    declarations : declaration list;
  }
end

module Linked : sig
  type expr = { id : node_id; desc : expr_desc }
  and expr_desc =
    | Literal of int
    | Ref of name * symbol_id
    | Pair of expr * expr
    | Let of string * symbol_id * expr * expr

  type declaration = {
    id : node_id;
    name : string;
    symbol : symbol_id;
    exported : bool;
    value : expr;
  }

  type module_ = {
    id : node_id;
    name : string;
    imports : Ast.import list;
    opens : Ast.opening list;
    declarations : declaration list;
  }
end

type diagnostic_kind =
  | Duplicate_module of string
  | Duplicate_declaration of string
  | Duplicate_alias of string
  | Missing_module of string
  | Undeclared_open_alias of string
  | Unknown_alias of string
  | Unresolved_name of name
  | Not_exported of string * string
  | Ambiguous_name of string * (string * symbol_id) list

type diagnostic = {
  node : node_id;
  module_name : string;
  kind : diagnostic_kind;
}

(* Includes every declared import, including duplicates and missing targets. *)
type import_edge = {
  node : node_id;
  source : string;
  target : string;
  alias : string;
}

type dependency_group = {
  modules : string list;
  cyclic : bool;
  self_loops : string list;
}

type graph = { vertices : string list; edges : import_edge list }
type report = {
  diagnostics : diagnostic list;
  linked : Linked.module_ list option;
  graph : graph;
  groups : dependency_group list;
}

(* Symbol allocation and diagnostic ordering are deterministic for the same
   input order. Globals are allocated first, then Let binders in traversal order.
   Ref symbols identify their declaration, not a separate reference identity.
   Node IDs supplied by the caller must be globally distinct.
   A failed resolution returns no partial linked AST, but retains the graph. *)
val resolve : Ast.module_ list -> report
