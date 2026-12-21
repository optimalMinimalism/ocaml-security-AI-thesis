module String_set : Set.S with type elt = string

type expr =
  | Noop
  | Raise of string
  | Call of string
  | Sequence of expr list
  | Choice of expr list
  | Handle of expr * (string * expr) list

type procedure = {
  name : string;
  body : expr;
  declared : string list option;
}

type program = {
  exceptions : string list;
  procedures : procedure list;
}

type procedure_report = {
  name : string;
  inferred : string list;
  undeclared : string list option;
  declared_not_inferred : string list option;
}

type report = procedure_report list

(** Compute the least fixed point, starting from empty effects.
    Procedure names must be distinct and references must exist. *)
val analyze : program -> report
