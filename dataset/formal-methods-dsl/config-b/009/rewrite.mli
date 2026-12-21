type term = Var of string | App of string * term list

type rule = { lhs : term; rhs : term }

type program

type error =
  | Syntax_error of { offset : int; message : string }
  | Duplicate_symbol of { offset : int; name : string }
  | Unknown_symbol of { offset : int; name : string }
  | Arity_mismatch of { offset : int; name : string; expected : int; actual : int }
  | Invalid_rule of { offset : int; message : string }
  | Variable_in_start of { offset : int; name : string }
  | Negative_step_limit of int

type step = { rule_index : int; position : int list; result : term }

type stop_reason = Normal_form | Cycle of int | Step_limit

type report = {
  initial : term;
  steps : step list;
  final : term;
  reason : stop_reason;
}

val parse : string -> (program, error) result
val run : program -> max_steps:int -> (report, error) result
val string_of_term : term -> string
val string_of_error : error -> string
