type symbol = T of string | N of string

type production = { id : int; lhs : string; rhs : symbol list }
type grammar = { start : string; productions : production list }
type lookahead = Terminal of string | End

(** Terminal lookaheads are ordered by name, before [End]. *)
type cell = {
  nonterminal : string;
  lookahead : lookahead;
  production_ids : int list;
}

type report = {
  nullable : string list;
  first : (string * string list) list;
  follow : (string * lookahead list) list;
  table : cell list;
  conflicts : cell list;
}

(** Returns structural diagnostics instead of a report if the start symbol
    is undeclared, a referenced nonterminal has no productions, or production
    identifiers are duplicated. Nonterminals are declared by production
    left-hand sides. Results are sorted and contain no duplicates. *)
val analyze : grammar -> (report, string list) result
