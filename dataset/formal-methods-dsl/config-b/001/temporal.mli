(** Formule temporali su tracce finite. *)
type formula

type error =
  | Syntax_error of { offset : int; message : string }
  | Empty_trace

type evaluation = {
  values : bool array;
  initial : bool;
}

(** Analizza l'intero input. Gli offset sono indici di byte, a partire da zero.
    Gli spazi bianchi sono ammessi fra i token, non dentro gli identificatori. *)
val parse : string -> (formula, error) result

(** Valuta una formula su una traccia non vuota. X ha semantica forte. *)
val evaluate : formula -> string list list -> (evaluation, error) result
