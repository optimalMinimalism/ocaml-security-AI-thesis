type term = Var of string | App of string * term list

type error =
  | Syntax_error of int * string
  | Duplicate_symbol of int * string
  | Unknown_symbol of int * string
  | Arity_mismatch of int * string * int * int
  | Invalid_rule of int * string
  | Variable_in_start of int * string
  | Negative_limit of int

type program

type step = { rule_index : int; position : int list; result : term }
type stop_reason = Normal_form | Cycle of int | Step_limit
type report = { initial : term; steps : step list; final : term; reason : stop_reason }

val parse : string -> (program, error) result
val run : program -> max_steps:int -> (report, error) result
val string_of_term : term -> string
val string_of_error : error -> string
