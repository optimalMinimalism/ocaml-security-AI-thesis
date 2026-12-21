type dimension = {
  length : int;
  mass : int;
  time : int;
}

type checked_expression = {
  dimension : dimension;
  canonical : string;
}

type error = {
  offset : int;
  message : string;
}

val check : string -> (checked_expression list, error) result
