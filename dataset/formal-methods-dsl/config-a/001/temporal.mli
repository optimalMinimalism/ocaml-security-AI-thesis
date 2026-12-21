(** Formule temporali su tracce finite. *)
type formula

type error =
  | Syntax_error of { offset : int; message : string }
  | Empty_trace

type evaluation = {
  values : bool array;
  initial : bool;
}

(** Analizza l'intero input. Gli offset sintattici partono da zero;
    quello di fine input coincide con la lunghezza della stringa. *)
val parse : string -> (formula, error) result

(** Valuta la formula in ogni posizione. X ha semantica forte:
    nell'ultima posizione vale falso. Una traccia vuota produce Empty_trace. *)
val evaluate : formula -> string list list -> (evaluation, error) result
