type span = { start_offset : int; end_offset : int }

type expr = { span : span; node : expr_node }
and expr_node =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * expr
  | Apply of expr * expr
  | Pair of expr * expr
  | If of expr * expr * expr
  | Let of string * expr * expr

type command = { span : span; action : command_action }
and command_action =
  | Declare of string * expr
  | Query of expr
  | Undo

type origin =
  | Variable_lookup
  | Application
  | If_condition
  | If_branches
  | Undo_history

type diagnostic_kind =
  | Unknown_variable of string
  | Constructor_mismatch of { left : string; right : string }
  | Infinite_type of { left : string; right : string }
  | Empty_history

type diagnostic = {
  span : span;
  origin : origin;
  kind : diagnostic_kind;
}

(** Schemes are rendered as [forall ['a, ...]. type], including an empty
    quantifier list for monomorphic schemes. Query results use this same
    representation, generalizing only for display. *)
type outcome =
  | Declared of string * string
  | Queried of string
  | Undone of string
  | Failed of diagnostic

type report = {
  outcome : outcome;
  bindings : (string * string) list;
}

type session
val empty : unit -> session
val execute : session -> command -> session * report
val run : command list -> report list
