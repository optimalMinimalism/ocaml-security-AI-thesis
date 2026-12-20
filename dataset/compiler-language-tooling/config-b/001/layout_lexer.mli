type position = { line : int; column : int }

type kind =
  | WORD of string
  | INT of string
  | COLON
  | NEWLINE
  | INDENT
  | DEDENT
  | EOF

type token = { kind : kind; position : position }
type error = { position : position; message : string }

(** Analizza il sorgente senza conversione numerica degli interi.
    Le colonne contano i byte; i token ordinari ammessi sono ASCII.
    Le tabulazioni sono vietate anche nei commenti.
    NEWLINE usa la posizione subito dopo il contenuto della riga,
    prima dell'eventuale terminatore LF o CRLF.
    Un CR non seguito da LF non costituisce un terminatore. *)
val lex : string -> (token list, error) result
