(** Parser incrementale di risposte SMTP. Usa soltanto la libreria standard.
    Le stringhe sono sequenze di byte; gli offset contano i byte da zero.
    Il formato dell'intestazione viene verificato alla ricezione del CRLF.
    I codici ammessi sono compresi tra 200 e 599. *)

type reply = {
  code : int;
  texts : string list;
}

type reason =
  | Invalid_digit of char
  | Invalid_code of int
  | Invalid_separator of char
  | Header_too_short
  | Bare_lf
  | Bare_cr
  | Inconsistent_code of { expected : int; actual : int }
  | Truncated_line
  | Unterminated_multiline of int

type parse_error = {
  reason : reason;
  offset : int;
}

type item = Reply of reply | Error of parse_error

type t

val create : unit -> t

(** [feed t fragment] restituisce, nell'ordine, tutte le risposte completate
    e l'eventuale primo errore. Conserva righe e risposte incomplete.
    Dopo un errore o dopo [finish], restituisce sempre [[]].

    Invalid_digit e Invalid_separator indicano il byte errato;
    Invalid_code e Inconsistent_code indicano l'inizio della riga;
    Header_too_short indica il CR che termina l'intestazione incompleta;
    Bare_lf indica il LF isolato e Bare_cr il CR seguito da un altro byte.
    Non usare contemporaneamente la stessa istanza da più domini. *)
val feed : t -> string -> item list

(** Chiude il parser. Se rimangono byte di una riga, anche un solo CR,
    emette Truncated_line. Altrimenti, se rimane una risposta multilinea,
    emette Unterminated_multiline. Entrambi indicano l'offset di fine flusso,
    cioè il numero totale di byte ricevuti. Una chiusura tra risposte non
    produce elementi. Ogni chiamata successiva restituisce [[]]. *)
val finish : t -> item list
