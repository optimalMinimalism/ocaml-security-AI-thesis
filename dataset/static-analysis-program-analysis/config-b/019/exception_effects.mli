(** Exception effects for a finite program. Names are case-sensitive. *)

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

(** [analyze program] computes the least fixed point, starting with empty
    effects. Reports and exception lists are sorted by name. Declarations do
    not affect inference. Raises [Invalid_argument] for duplicate catalog or
    procedure names, duplicate handlers, or unknown references. *)
val analyze : program -> report
