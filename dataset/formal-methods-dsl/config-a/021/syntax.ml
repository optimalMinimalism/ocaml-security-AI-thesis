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
  | Function of string * ty * term
  | Apply of term * term
  | Let of string * term * term
  | If of term * term * term
  | Pair of term * term
  | First of term
  | Second of term
  | Inject_left of ty * term
  | Inject_right of ty * term
  | Case of term * string * term * string * term

let make pos node = { node; pos }

let string_of_ty ty =
  let rec render context ty =
    let precedence, text =
      match ty with
      | Int -> 4, "Int"
      | Bool -> 4, "Bool"
      | Product (a, b) -> 3, render 3 a ^ " * " ^ render 4 b
      | Sum (a, b) -> 2, render 2 a ^ " + " ^ render 3 b
      | Arrow (a, b) -> 1, render 2 a ^ " -> " ^ render 1 b
    in
    if precedence < context then "(" ^ text ^ ")" else text
  in
  render 0 ty
