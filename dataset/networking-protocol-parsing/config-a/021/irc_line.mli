(** Analisi di una singola riga IRC. Le posizioni sono indici di byte
    nella stringa originale; [String.length input] indica la fine dell'input.
    Gli spazi separatori sono esclusivamente ASCII SP (0x20).
    Non vengono imposti limiti alla lunghezza o al numero dei parametri. *)

type command = Named of string | Numeric of int

type tag = string * string option

type message = {
  tags : tag list;
  prefix : string option;
  command : command;
  params : string list;
}

type error = {
  position : int;
  description : string;
}

(** [parse input] conserva ordine e duplicati dei tag, ordine dei parametri,
    maiuscole/minuscole del comando e contenuto del prefisso (senza ':').
    [None] identifica un tag senza '=', [Some ""] un valore vuoto.
    Accetta un CRLF finale facoltativo e spazi separatori ripetuti,
    anche all'inizio e alla fine della riga.
    NUL, CR e LF nel corpo della riga sono errori.
    I comandi testuali contengono solo lettere ASCII; quelli numerici
    contengono esattamente tre cifre ASCII. *)
val parse : string -> (message, error) result
