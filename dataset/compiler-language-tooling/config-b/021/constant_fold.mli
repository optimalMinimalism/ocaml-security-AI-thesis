(** Source offsets: [start_offset] inclusive, [end_offset] exclusive. *)
type span = { start_offset : int; end_offset : int }

type expr = { span : span; node : node }
and node =
  | Int of int64
  | Bool of bool
  | Var of string
  | Add of expr * expr
  | Sub of expr * expr
  | Mul of expr * expr
  | Div of expr * expr
  | Eq of expr * expr
  | Lt of expr * expr
  | Not of expr
  | If of expr * expr * expr

type diagnostic = { span : span; message : string }

type result = {
  ast : expr;
  replacements : int;
  diagnostics : diagnostic list;
}

(** Simplify a well-typed expression. Diagnostics follow left-to-right
    visitation order. Unselected branches of constant conditionals are
    not visited. Every replacement retains the replaced node's span. *)
val fold : expr -> result
