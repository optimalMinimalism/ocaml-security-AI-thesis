(** Analisi esplicita della copertura di tuple enumerative. *)

type enum_declaration = {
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
  clause_index : int;
  newly_covered : tuple list;
  unreachable : bool;
}

type report = {
  clause_reports : clause_report list;
  missing : tuple list;
  exhaustive : bool;
}

type error = { message : string }

val error_to_string : error -> string

val analyze :
  declarations:enum_declaration list ->
  tuple_types:string list ->
  clauses:clause list ->
  (report, error) result
(** Valida tutti gli input prima dell'analisi. La lista [tuple_types] deve
    essere non vuota; la lista delle clausole può essere vuota.
    Gli indici delle clausole e delle posizioni partono da zero.
    Le tuple di ogni risultato sono ordinate lessicograficamente secondo
    l'ordine dichiarato dei costruttori, prima posizione più esterna.
    I nomi dei costruttori sono locali al relativo tipo enumerativo.
    Il prodotto cartesiano viene enumerato interamente in memoria. *)
