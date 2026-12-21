type term = Var of string | App of string * term list

type program

type error_kind =
  | Syntax_error of string
  | Duplicate_symbol of string
  | Unknown_symbol of string
  | Arity_mismatch of { symbol : string; expected : int; actual : int }
  | Invalid_rule of string
  | Variable_in_start of string
  | Negative_limit of int

type error = { offset : int option; kind : error_kind }

type step = {
  rule_index : int;
  position : int list;
  result : term;
}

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
