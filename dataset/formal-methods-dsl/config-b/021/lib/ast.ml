type ty =
  | Int
  | Bool
  | Product of ty * ty
  | Sum of ty * ty
  | Arrow of ty * ty

type term = { node : node; pos : Lexing.position }
and node =
  | Integer of string
  | Boolean of bool
  | Variable of string
  | Lambda of string * ty * term
  | Apply of term * term
  | Let of string * term * term
  | If of term * term * term
  | Pair of term * term
  | Fst of term
  | Snd of term
  | Inl of ty * term
  | Inr of ty * term
  | Case of term * string * term * string * term

let make pos node = { node; pos }

let string_of_ty ty =
  let rec print context ty =
    let precedence, text =
      match ty with
      | Int -> 4, "Int"
      | Bool -> 4, "Bool"
      | Product (a, b) -> 3, print 3 a ^ " * " ^ print 4 b
      | Sum (a, b) -> 2, print 2 a ^ " + " ^ print 3 b
      | Arrow (a, b) -> 1, print 2 a ^ " -> " ^ print 1 b
    in
    if precedence < context then "(" ^ text ^ ")" else text
  in
  print 0 ty
