(** Parser di operatori infissi configurabili, senza dipendenze esterne.
    Gli intervalli sono offset di byte nel testo originale: [start, stop). *)

type associativity = Left | Right | Nonassoc

type operator = {
  symbol : string;
  precedence : int;
  associativity : associativity;
}

type span = { start : int; stop : int }

type ast = { node : node; span : span }
and node =
  | Integer of string
  | Identifier of string
  | Binary of { operator : string; left : ast; right : ast }

type error = {
  span : span option;
  description : string;
}

(** [parse operators text] valida prima la configurazione, poi analizza
    un'intera espressione. Gli errori di configurazione hanno [span = None].
    Le parentesi non introducono nodi, ma estendono l'intervallo del nodo
    racchiuso. Gli interi sono conservati come stringhe, senza conversioni
    numeriche e senza limiti di rappresentazione macchina.

    Alla stessa precedenza tutti gli operatori devono avere la stessa
    associatività. Una catena non associativa richiede parentesi esplicite.
    Non sono previsti operatori prefissi né applicazioni di funzione. *)
val parse : operator list -> string -> (ast, error) result
