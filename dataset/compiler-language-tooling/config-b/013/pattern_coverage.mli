(** Analisi esaustiva di clausole su prodotti di tipi enumerativi. *)

type enum_decl = { name : string; constructors : string list }
type pattern = Any | Constructor of string
type clause = { patterns : pattern list; equalities : (int * int) list }
type clause_report = { index : int; first_covered : string list list; unreachable : bool }
type report = { clauses : clause_report list; missing : string list list; exhaustive : bool }
type error = string

(** [analyze declarations tuple_types clauses] valida tutti gli input e restituisce
    le tuple nell'ordine lessicografico indotto dai costruttori dichiarati.
    Gli indici delle clausole e delle posizioni partono da zero. *)
val analyze : enum_decl list -> string list -> clause list -> (report, error) result
