type node_id = int
type symbol_id = int

module Ast : sig
  type name = Simple of string | Qualified of string * string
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
    expr : expr;
  }
  type import = { id : node_id; module_name : string; alias : string }
  type open_alias = { id : node_id; alias : string }
  type modul = {
    id : node_id;
    name : string;
    imports : import list;
    opens : open_alias list;
    declarations : declaration list;
  }
end

module Linked : sig
  type expr = { id : node_id; desc : expr_desc }
  and expr_desc =
    | Literal of int
    | Ref of Ast.name * symbol_id
    | Pair of expr * expr
    | Let of string * symbol_id * expr * expr

  type declaration = {
    id : node_id;
    name : string;
    exported : bool;
    symbol : symbol_id;
    expr : expr;
  }
  type modul = {
    id : node_id;
    name : string;
    imports : Ast.import list;
    opens : Ast.open_alias list;
    declarations : declaration list;
  }
end

type candidate = {
  module_name : string;
  name : string;
  symbol : symbol_id;
}

type diagnostic_kind =
  | Duplicate_module of { name : string; first_id : node_id }
  | Duplicate_global of { name : string; first_id : node_id }
  | Duplicate_import_alias of { alias : string; first_id : node_id }
  | Unknown_import_module of string
  | Unknown_open_alias of string
  | Unknown_import_alias of string
  | Unresolved_name of string
  | Unknown_member of { target_module : string; name : string }
  | Non_exported_member of { target_module : string; name : string }
  | Ambiguous_name of { name : string; candidates : candidate list }

type diagnostic = {
  module_name : string;
  node_id : node_id;
  kind : diagnostic_kind;
}

(** One edge per declared import, including duplicates and missing targets. *)
type edge = {
  source : string;
  target : string;
  alias : string;
  import_id : node_id;
  target_exists : bool;
}
type graph = { modules : string list; edges : edge list }

(** Includes singleton, acyclic components. Members and components are ordered
    by first appearance in the input, not topologically. *)
type component = {
  members : string list;
  cyclic : bool;
  self_loop : bool;
}

type report = {
  linked : Linked.modul list option;
  diagnostics : diagnostic list;
  graph : graph;
  components : component list;
}

(** Node identifiers must be distinct across the input AST.
    Symbols start at zero. Globals are allocated first, in input order;
    local bindings follow, visiting initializers before allocating the binder.
    Every invocation has its own symbol counter.
    [linked] is [Some _] exactly when [diagnostics] is empty.
    Missing import targets remain in the graph's edges but do not participate
    in its strongly connected components. *)
val resolve : Ast.modul list -> report
