(** Dimensioni nell'ordine lunghezza, massa, tempo. *)
type dimension = { length : int; mass : int; time : int }

type checked_expression = {
  dimension : dimension;
  canonical : string;
}

type error_kind =
  | Syntax_error of string
  | Unknown_variable of string
  | Duplicate_variable of string
  | Incompatible_dimensions of dimension * dimension

type error = { offset : int; kind : error_kind }

(** Offset in byte, a partire da zero. Nessun risultato parziale.
    Gli esponenti e le operazioni dimensionali devono rientrare in [int]. *)
val check : string -> (checked_expression list, error) result
