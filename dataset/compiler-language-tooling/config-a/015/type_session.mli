(** Hindley–Milner type inference for a small functional language.

    Requires OCaml 5.x and only the standard library. Run the example with
    [dune exec ./main.exe]. *)

type span = { start_pos : int; end_pos : int }

type expr = { node : expr_node; span : span }
and expr_node =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * expr
  | Apply of expr * expr
  | Pair of expr * expr
  | If of expr * expr * expr
  | Let of string * expr * expr

type command = { action : command_action; span : span }
and command_action =
  | Declare of string * expr
  | Query of expr
  | Undo

type origin = Application | If_condition | If_branches

type diagnostic_kind =
  | Unknown_variable of string
  | Type_mismatch of { origin : origin; left : string; right : string }
  | Recursive_type of { origin : origin; left : string; right : string }
  | Empty_history

type diagnostic = { span : span; kind : diagnostic_kind }

type outcome =
  | Declared of string * string
  | Queried of string
  | Undone of string
  | Error of diagnostic

type report = { outcome : outcome; bindings : (string * string) list }

type session

val empty : unit -> session
val execute : session -> command -> session * report
val run : command list -> report list
