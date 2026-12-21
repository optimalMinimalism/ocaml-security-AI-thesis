type formula

type error =
  | Syntax_error of { offset : int; message : string }
  | Empty_trace

type evaluation = {
  values : bool array;
  initial : bool;
}

val parse : string -> (formula, error) result
val evaluate : formula -> string list list -> (evaluation, error) result
