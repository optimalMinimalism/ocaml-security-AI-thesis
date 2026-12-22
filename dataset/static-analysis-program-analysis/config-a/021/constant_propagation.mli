module String_map : Map.S with type key = string

type operand = Lit of int | Var of string

type expr =
  | Operand of operand
  | Add of operand * operand
  | Sub of operand * operand

type instruction = Assign of string * expr

type terminator =
  | Return of operand
  | Jump of string
  | Branch_eq of operand * operand * string * string

type block = {
  id : string;
  instructions : instruction list;
  terminator : terminator;
}

type program = {
  entry : string;
  variables : string list;
  blocks : block list;
}

type value = Constant of int | Unknown

type state =
  | Unreachable
  | Reachable of value String_map.t

type block_state = {
  block_id : string;
  input : state;
  output : state;
}

type result = {
  states : block_state list;
  unreachable : string list;
  simplified : program;
}

(** Tutte le variabili iniziano con valore Unknown.
    Gli stati e i blocchi restituiti mantengono l'ordine del programma.
    Precondizioni: ingresso esistente, identificatori unici, successori
    esistenti e tutte le variabili usate dichiarate in [variables]. *)
val analyze : program -> result
