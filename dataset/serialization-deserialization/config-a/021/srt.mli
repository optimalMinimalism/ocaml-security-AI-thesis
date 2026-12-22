(** Sottotitoli nell'ordine del documento; tempi in millisecondi. *)
type subtitle = {
  start_ms : int;
  end_ms : int;
  text : string list;
}

type error = {
  line : int;
  message : string;
}

(** Accetta LF e CRLF, anche senza separatore finale.
    Gli indici devono contenere soltanto cifre; vengono rinumerati in uscita.
    Le ore hanno almeno due cifre, minuti e secondi sono compresi tra 00 e 59.
    I timestamp devono essere rappresentabili come [int].
    Le righe vuote iniziali, finali o ripetute vengono ignorate. *)
val decode : string -> (subtitle list, error) result

(** Mantiene l'ordine, elimina gli elementi con fine strettamente negativa
    e porta a zero gli inizi negativi. I tempi oltre [max_int] vengono
    saturati a [max_int], evitando overflow. Presuppone intervalli validi. *)
val shift : int -> subtitle list -> subtitle list

(** Produce SRT con LF, numerazione da 1 e un separatore dopo ogni blocco.
    Solleva [Invalid_argument] per intervalli negativi o invertiti, testo
    assente, righe di testo vuote o contenenti CR/LF. *)
val encode : subtitle list -> string
