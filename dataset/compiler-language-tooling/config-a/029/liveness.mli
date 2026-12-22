(** Analisi delle variabili vive su un grafo di controllo. *)
module VarSet : Set.S with type elt = string

type operator = Add | Sub | Mul

type expr =
  | Const of int
  | Var of string
  | Binop of operator * expr * expr

type instruction =
  | Assign of string * expr
  | Print of expr

type terminator =
  | Jump of string
  | Branch of expr * string * string
  | Return of expr option

type block = {
  label : string;
  instructions : instruction list;
  terminator : terminator;
}

type func = {
  entry : string;
  blocks : block list;
}

type instruction_liveness = {
  index : int;
  before : VarSet.t;
  after : VarSet.t;
}

type block_liveness = {
  live_in : VarSet.t;
  live_out : VarSet.t;
  instruction_liveness : instruction_liveness list;
}

type block_report = {
  name : string;
  reachable : bool;
  predecessors : string list;
  successors : string list;
  use : VarSet.t;
  def : VarSet.t;
  liveness : block_liveness option;
}

type dead_assignment = {
  block : string;
  index : int;
  destination : string;
}

type report = {
  blocks : block_report list;
  dead_assignments : dead_assignment list;
}

(** [analyze f] conserva l'ordine dei blocchi e delle istruzioni.
    I predecessori sono ordinati come i blocchi nell'input; i successori
    seguono l'ordine del terminatore, senza duplicati.
    Solo i blocchi raggiungibili partecipano al punto fisso.
    Per gli altri [liveness] vale [None].

    Le assegnazioni segnalate hanno destinazione assente dall'insieme vivo
    immediatamente dopo l'istruzione; nessuna istruzione viene eliminata.

    @raise Invalid_argument se l'ingresso manca, le etichette sono duplicate
    oppure una destinazione non esiste. *)
val analyze : func -> report
