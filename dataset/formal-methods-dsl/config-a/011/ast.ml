type ty = Int | Bool | Product of ty * ty | Sum of ty * ty | Arrow of ty * ty

type position = { line : int; column : int }

type expr = { pos : position; node : node }
and node =
  | Integer
  | Boolean
  | Variable of string
  | Function of string * ty * expr
  | Apply of expr * expr
  | Let of string * expr * expr
  | If of expr * expr * expr
  | Pair of expr * expr
  | Fst of expr
  | Snd of expr
  | Inl of ty * expr
  | Inr of ty * expr
  | Case of expr * string * expr * string * expr

let position (p : Lexing.position) =
  { line = p.pos_lnum; column = p.pos_cnum - p.pos_bol + 1 }

let expr p node = { pos = position p; node }
