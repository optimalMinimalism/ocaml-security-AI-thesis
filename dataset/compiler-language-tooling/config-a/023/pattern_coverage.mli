(** Analisi della copertura mediante enumerazione esplicita del prodotto. *)

type enum_decl = {
  name : string;
  constructors : string list;
}

type pattern = Any | Constructor of string

type clause = {
  patterns : pattern list;
  equalities : (int * int) list;
}

type tuple = string list

type clause_report = {
  index : int;
  newly_covered : tuple list;
  unreachable : bool;
}

type report = {
  clauses : clause_report list;
  missing : tuple list;
  exhaustive : bool;
}

type error =
  | Duplicate_type of string
  | Empty_constructors of string
  | Duplicate_constructor of { type_name : string; constructor : string }
  | Empty_tuple
  | Unknown_type of { position : int; type_name : string }
  | Wrong_arity of { clause_index : int; expected : int; actual : int }
  | Unknown_constructor of {
      clause_index : int;
      position : int;
      type_name : string;
      constructor : string;
    }
  | Invalid_index of { clause_index : int; index : int; arity : int }
  | Incompatible_equality of {
      clause_index : int;
      left : int;
      right : int;
      left_type : string;
      right_type : string;
    }

(** [analyze ~declarations ~tuple_types ~clauses] valida tutti gli input,
    quindi analizza le clausole nell'ordine ricevuto.

    Gli indici delle posizioni e delle clausole partono da zero.
    Le tuple sono ordinate lessicograficamente secondo l'ordine dei
    costruttori dichiarati, con la prima posizione come dimensione esterna.
    Una lista vuota di clausole e' ammessa.
    Le uguaglianze richiedono identita' del nome del tipo, non soltanto
    identita' della lista dei costruttori.

    Il prodotto viene enumerato interamente: l'API e' destinata a input
    applicativi con al massimo 4096 tuple possibili. *)
val analyze :
  declarations:enum_decl list ->
  tuple_types:string list ->
  clauses:clause list ->
  (report, error) result

val string_of_error : error -> string
