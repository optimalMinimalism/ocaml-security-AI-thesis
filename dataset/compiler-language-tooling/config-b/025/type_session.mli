(** Intervalli semiaperti [start_pos, end_pos), forniti dal chiamante. *)
type span = { start_pos : int; end_pos : int }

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
  | Type_mismatch of string * string
  | Recursive_type of string * string
  | Empty_history

type diagnostic = {
  span : span;
  origin : origin;
  kind : diagnostic_kind;
}

(** Gli schemi sono testi canonici con quantificatori espliciti.
    Query generalizza soltanto per la visualizzazione. *)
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

val string_of_origin : origin -> string
val string_of_diagnostic : diagnostic -> string
val string_of_report : report -> string
