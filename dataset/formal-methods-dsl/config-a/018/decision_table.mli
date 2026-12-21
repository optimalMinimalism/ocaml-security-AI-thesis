type value = Bool of bool | Int of int | Enum of string * string

type domain = Booleans of bool list | Integers of int list | Enumeration of string * string list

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
type checked

type overlap_kind = Concordant | Discordant
type overlap = { first : string; second : string; kind : overlap_kind; witness : assignment }
type unselected_reason = Impossible | Always_preceded
type unselected = { row_id : string; reason : unselected_reason }
type report = {
  uncovered_count : int;
  uncovered_example : assignment option;
  overlaps : overlap list;
  unselected : unselected list;
}
type evaluation = Match of string * string | No_match

val check : table -> (checked, error list) result
val analyze : checked -> report
val evaluate : checked -> assignment -> (evaluation, error list) result
