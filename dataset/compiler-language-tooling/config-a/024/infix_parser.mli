(** Gli intervalli sono offset di byte: inizio incluso, fine esclusa. *)
type span = { start_offset : int; end_offset : int }

type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type expr = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of string * expr * expr

type error_kind = Configuration | Lexical | Syntax

type error = {
  kind : error_kind;
  span : span option;
  message : string;
}

(** Gli errori di configurazione hanno [span = None].
    A fine input l'intervallo e' vuoto all'offset finale.
    Gli interi conservano la rappresentazione originale, senza conversioni.
    Le parentesi estendono l'intervallo del nodo racchiuso. *)
val parse : operator list -> string -> (expr, error) result
