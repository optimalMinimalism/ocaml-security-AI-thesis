(** Resolver per AST già costruiti. Tutti gli identificatori di nodo devono
    essere distinti nell'intero input; i nomi dei moduli devono essere distinti. *)

type node_id = int
type symbol_id = int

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

type linked_expr = { id : node_id; desc : linked_expr_desc }
and linked_expr_desc =
  | LLiteral of int
  | LRef of name * symbol_id
  | LPair of linked_expr * linked_expr
  | LLet of string * symbol_id * linked_expr * linked_expr

type linked_declaration = {
  id : node_id;
  name : string;
  exported : bool;
  symbol : symbol_id;
  expr : linked_expr;
}

type linked_module = {
  id : node_id;
  name : string;
  imports : import list;
  opens : open_alias list;
  declarations : linked_declaration list;
}

type diagnostic_kind =
  | Duplicate_module of string
  | Duplicate_declaration of string
  | Duplicate_alias of string
  | Unknown_module of string
  | Unknown_open_alias of string
  | Unknown_import_alias of string
  | Unresolved_name of string
  | Not_exported of string * string
  | Ambiguous_name of string * string list

type diagnostic = { node : node_id; kind : diagnostic_kind }

(** Un arco per ogni importazione dichiarata, anche se il destinatario non esiste. *)
type edge = { source : string; target : string; alias : string; node : node_id }
type component = { modules : string list; self_loop : bool; cyclic : bool }
type report = {
  diagnostics : diagnostic list;
  linked : linked_module list option;
  graph : edge list;
  components : component list;
}

(** Gli ID di simbolo partono da 0. Le globali sono assegnate nell'ordine
    dei moduli e delle dichiarazioni; seguono i Let in ordine di visita
    preordine. I riferimenti condividono l'ID della dichiarazione associata.
    Gli errori non impediscono la raccolta degli altri errori; [linked] è
    presente soltanto se non vi sono diagnostiche. Le componenti includono
    anche i moduli isolati e sono ordinate secondo la prima posizione input. *)
val resolve : modul list -> report
