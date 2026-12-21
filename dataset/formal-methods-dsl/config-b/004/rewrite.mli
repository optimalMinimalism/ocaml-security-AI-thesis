(** Riscrittura deterministica del primo ordine. *)

type term =
  | Var of string
  | App of string * term list

(** I programmi possono essere costruiti solo tramite [parse]. *)
type program

type rule_error =
  | Variable_at_root
  | Unbound_rhs_variable of string

type error =
  | Syntax_error of { offset : int; message : string }
  | Duplicate_symbol of { offset : int; name : string }
  | Unknown_symbol of { offset : int; name : string }
  | Wrong_arity of {
      offset : int;
      name : string;
      expected : int;
      actual : int;
    }
  | Invalid_rule of { offset : int; reason : rule_error }
  | Variable_in_start of { offset : int; name : string }
  | Negative_limit of int

type step = {
  rule_index : int;
  position : int list;
  result_term : term;
}

type stop_reason =
  | Normal_form
  | Cycle of int
  | Step_limit

type report = {
  initial : term;
  steps : step list;
  final : term;
  reason : stop_reason;
}

(** Dichiarazioni, poi regole, poi esattamente una direttiva start.
    Gli offset degli errori sono indici di byte a partire da zero. *)
val parse : string -> (program, error) result

(** Posizioni e indici delle regole partono da zero.
    [Cycle i] indica la precedente occorrenza nella sequenza dei termini,
    con il termine iniziale all'indice zero. La ricerca di una riscrittura
    precede il controllo del limite. *)
val run : program -> max_steps:int -> (report, error) result

val term_to_string : term -> string
val error_to_string : error -> string
