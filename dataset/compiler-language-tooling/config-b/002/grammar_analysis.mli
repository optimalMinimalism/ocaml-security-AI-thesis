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
  cells : cell list;
  conflicts : cell list;
}

(** Stringhe ordinate con [String.compare]; identificativi ordinati
    numericamente. I lookahead terminali precedono [End] e sono ordinati
    per nome. Le celle sono ordinate per non terminale, poi lookahead.
    Tutti gli elenchi sono privi di duplicati. FIRST e FOLLOW includono
    anche le voci con insieme vuoto. Le celle vuote sono omesse.
    [conflicts] contiene esattamente le celle con almeno due ID distinti.

    Sono errori strutturali: simbolo iniziale non dichiarato, riferimenti
    a non terminali senza produzioni e ID duplicati. Gli errori sono
    restituiti tutti insieme, ordinati lessicograficamente. *)
val analyze : grammar -> (report, string list) result
