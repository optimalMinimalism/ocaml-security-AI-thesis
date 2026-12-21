type symbol = T of string | N of string

type production = { id : int; lhs : string; rhs : symbol list }
type grammar = { start : string; productions : production list }
type lookahead = Terminal of string | End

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

val analyze : grammar -> (report, string list) result
