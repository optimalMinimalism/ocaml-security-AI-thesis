type enum_decl = { name : string; constructors : string list }
type pattern = Any | Constructor of string
type clause = { patterns : pattern list; equalities : (int * int) list }
type clause_report = { index : int; newly_covered : string list list; unreachable : bool }
type report = { clauses : clause_report list; missing : string list list; exhaustive : bool }
type error = string

(** Tuples follow constructor declaration order, with the first position outermost.
    Clause indices and equality indices are zero-based. *)
val analyze : enum_decl list -> string list -> clause list -> (report, error) result
