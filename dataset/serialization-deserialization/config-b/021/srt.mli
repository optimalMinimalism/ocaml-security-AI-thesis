(** Importazione, spostamento ed esportazione di sottotitoli SRT.
    Richiede OCaml 5.x; usa soltanto la libreria standard. *)

type subtitle = {
  start_ms : int;
  end_ms : int;
  lines : string list;
}

type error = {
  line : int;
  message : string;
}

(** Mantiene l'ordine del documento. Le righe degli errori partono da 1.
    Accetta LF e CRLF, separatori vuoti ripetuti e documenti vuoti.
    I timestamp hanno ore con almeno due cifre, minuti e secondi con
    due cifre e millisecondi con tre cifre. *)
val decode : string -> (subtitle list, error) result

(** Elimina gli elementi la cui fine spostata è strettamente negativa
    e limita a zero gli inizi negativi. Per evitare overflow, i tempi
    superiori a [max_int] vengono saturati a [max_int]. *)
val shift : int -> subtitle list -> subtitle list

(** Produce LF, numerazione consecutiva e una riga vuota dopo ogni blocco.
    Solleva [Invalid_argument] per tempi negativi, intervalli invertiti,
    testo assente, righe vuote o righe contenenti CR o LF.
    Le ore hanno almeno due cifre, senza limite artificiale a 99. *)
val encode : subtitle list -> string
