type symbol = T of string | N of string

type production = {
  id : int;
  lhs : string;
  rhs : symbol list;
}

type grammar = {
  start : string;
  productions : production list;
}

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

(** Analizza anche grammatiche ricorsive e cicliche.

    Sono dichiarati esclusivamente i non terminali presenti a sinistra
    di una produzione. Gli errori comprendono simbolo iniziale assente,
    riferimenti a non terminali non dichiarati e identificativi duplicati.

    Tutti gli elenchi sono privi di duplicati. I nomi sono ordinati con
    [String.compare], gli identificativi con [Int.compare]. I lookahead
    ordinano prima i terminali per nome, poi [End]. Le celle sono ordinate
    per non terminale e lookahead; vengono riportate solo celle non vuote.
    FIRST e FOLLOW includono una voce per ogni non terminale dichiarato,
    anche quando il relativo insieme è vuoto. FIRST non contiene epsilon.

    Una cella è in conflitto quando contiene almeno due identificativi
    distinti. I conflitti non costituiscono errori strutturali. *)
val analyze : grammar -> (report, string list) result
