type position = Lexing.position

type typ =
  | TInt
  | TBool
  | TProduct of typ * typ
  | TSum of typ * typ
  | TArrow of typ * typ

type expr = { pos : position; node : expr_node }
and expr_node =
  | Int of int
  | Bool of bool
  | Var of string
  | Fun of string * typ * expr
  | App of expr * expr
  | Let of string * expr * expr
  | If of expr * expr * expr
  | Pair of expr * expr
  | Fst of expr
  | Snd of expr
  | Inl of typ * expr
  | Inr of typ * expr
  | Case of expr * string * expr * string * expr

exception Error of position * string

let string_of_type t =
  let rec print context t =
    let precedence, body =
      match t with
      | TInt -> 4, "Int"
      | TBool -> 4, "Bool"
      | TProduct (a, b) -> 3, print 3 a ^ " * " ^ print 4 b
      | TSum (a, b) -> 2, print 2 a ^ " + " ^ print 3 b
      | TArrow (a, b) -> 1, print 2 a ^ " -> " ^ print 1 b
    in
    if precedence < context then "(" ^ body ^ ")" else body
  in
  print 0 t
