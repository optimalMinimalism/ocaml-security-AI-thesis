(** Finite decision tables. Enumeration follows variable and domain order;
    the last declared variable varies fastest. *)

type value = Bool of bool | Int of int | Enum of string * string

type domain =
  | Booleans of bool list
  | Integers of int list
  | Enumeration of string * string list

type variable = { name : string; domain : domain }

type expr =
  | Literal of value
  | Variable of string
  | Equal of expr * expr
  | Less_than of expr * expr
  | And of expr * expr
  | Or of expr * expr
  | Not of expr

type row = { id : string; condition : expr; action : string }
type table = { variables : variable list; rows : row list }
type assignment = (string * value) list

type error = { row_id : string option; message : string }

(** An abstract table whose declarations and conditions have been checked. *)
type checked

(** Returns all declaration and condition errors. Enum domain names may be
    shared only when their label lists are identical, including their order. *)
val check : table -> (checked, error list) result

type overlap_kind = Concordant | Discordant

type overlap = {
  first_row : string;
  second_row : string;
  kind : overlap_kind;
  witness : assignment;
}

type never_reason = Impossible_condition | Always_preceded

type never_selected = { row_id : string; reason : never_reason }

type report = {
  uncovered_count : int;
  uncovered_example : assignment option;
  overlaps : overlap list;
  never_selected : never_selected list;
}

(** Counts and witnesses range over all assignments, independently of priority
    for overlaps. Counts must fit in an OCaml [int]. *)
val analyze : checked -> report

type evaluation = Match of { row_id : string; action : string } | No_match

(** The assignment must contain every declared variable exactly once, no
    others, and only values belonging to the respective domains. *)
val evaluate : checked -> assignment -> (evaluation, error list) result
