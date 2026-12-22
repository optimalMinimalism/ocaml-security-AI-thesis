(** Propagazione di costanti su un grafo di blocchi. *)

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

type abstract_value = Unknown | Constant of int

type environment = abstract_value String_map.t

(** [Unreachable] e' il fondo del reticolo; [Unknown] e' il massimo
    del reticolo dei valori di una variabile raggiungibile. *)
type state = Unreachable | Reachable of environment

type block_state = {
  block_id : string;
  in_state : state;
  out_state : state;
}

type result = {
  states : block_state list;
  unreachable_blocks : string list;
  simplified : program;
}

(** [analyze p] calcola il punto fisso e riscrive il programma.
    Gli stati comprendono tutti i blocchi originali, nel loro ordine.
    Anche i blocchi conservati mantengono l'ordine originale.
    Ogni ambiente raggiungibile contiene tutte le variabili dichiarate.

    Gli interi seguono la semantica delle operazioni [+] e [-] di OCaml,
    compreso il loro comportamento in caso di overflow.

    Solleva [Invalid_argument] per identificatori di blocco duplicati,
    ingresso o successori inesistenti, variabili duplicate o usi di
    variabili non dichiarate. *)
val analyze : program -> result
