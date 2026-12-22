module String_set : Set.S with type elt = string
module String_map : Map.S with type key = string

type expr =
  | Int of int
  | Var of string
  | Add of expr * expr
  | Mul of expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  id : string;
  instructions : instruction list;
  terminator : terminator;
}

type program = {
  blocks : block list;
  entry : string;
  declared_variables : string list;
  initially_initialized : string list;
}

type block_facts = {
  in_set : String_set.t;
  out_set : String_set.t;
}

type diagnostic = {
  variable : string;
  block : string;
  position : int;
}

type analysis_result = {
  reachable : String_set.t;
  facts : block_facts String_map.t;
  diagnostics : diagnostic list;
}

(** [analyze p] calcola l'assegnamento certo sui soli blocchi raggiungibili.
    Gli identificatori dei blocchi devono essere univoci, l'ingresso deve
    esistere e tutti i riferimenti devono essere dichiarati.

    L'ingresso ha anche un predecessore esterno con insieme
    [initially_initialized]. Le condizioni non vengono valutate.

    Le posizioni partono da zero; il terminatore occupa la posizione
    [List.length instructions]. Le diagnostiche sono distinte e ordinate
    per blocco, posizione e variabile, usando [String.compare] per le stringhe.
*)
val analyze : program -> analysis_result
