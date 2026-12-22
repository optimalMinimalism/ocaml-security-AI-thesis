type operator = Add | Subtract | Multiply | Divide

type expr =
  | Number of float
  | Cell of string
  | Binary of operator * expr * expr
  | Call of string * expr list

type error = { path : string; message : string }

val decode : string -> (expr, error) result
val encode : expr -> (string, error) result
