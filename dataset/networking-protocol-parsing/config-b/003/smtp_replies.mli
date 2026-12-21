(** Parser incrementale di risposte SMTP. Le stringhe sono sequenze di byte.
    Gli offset sono assoluti, a partire da zero. *)

type reply = {
  code : int;
  texts : string list;
}

type reason =
  | Invalid_code_character of char
  | Invalid_code of string
  | Invalid_separator of char
  | Line_too_short
  | Bare_lf
  | Cr_not_followed_by_lf
  | Inconsistent_code of { expected : int; actual : int }
  | Truncated_line
  | Unterminated_multiline

type parse_error = {
  reason : reason;
  offset : int;
}

type item = Reply of reply | Error of parse_error

type t

val create : unit -> t

(** Restituisce tutti gli elementi prodotti, in ordine. Il primo errore rende
    il parser inattivo: le chiamate successive non producono elementi.
    I frammenti vuoti non hanno effetto. *)
val feed : t -> string -> item list

(** Chiude definitivamente il parser. Se una riga e' incompleta, produce
    [Truncated_line]; altrimenti una multilinea aperta produce
    [Unterminated_multiline]. Entrambi usano come offset la lunghezza totale
    del flusso. Le chiamate successive restituiscono [[]]. *)
val finish : t -> item list

(** Convenzioni degli altri offset:
    - carattere non numerico, separatore errato, LF isolato: byte incriminato;
    - codice fuori intervallo o incoerente: inizio della riga;
    - riga troppo corta: CR che la termina;
    - CR non seguito da LF: posizione del CR.
    I controlli dell'intestazione sono eseguiti durante la lettura; un errore
    gia' rilevato prevale quindi su un'eventuale successiva fine del flusso. *)
