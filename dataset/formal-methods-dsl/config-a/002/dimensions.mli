(** Dimensioni fisiche: lunghezza, massa e tempo. *)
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

type error = {
  offset : int;
  kind : error_kind;
}

(** Gli offset sono indici di byte, a partire da zero.
    Gli errori sono restituiti durante l'elaborazione da sinistra a destra;
    in caso di errore non vengono restituiti risultati parziali. *)
val check : string -> (checked_expression list, error) result
