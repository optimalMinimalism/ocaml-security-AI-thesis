(** Gestore immutabile di segnalazioni RGB. I tempi sono in millisecondi. *)

type colore = { rosso : int; verde : int; blu : int }
type passo = { colore : colore; durata : int64 }
type segnalazione = {
  chiave : string;
  priorita : int;
  sequenza : passo list;
  durata_totale : int64 option;
}

type evento =
  | Attiva of int64 * segnalazione
  | Rimuovi of int64 * string
  | Aggiorna of int64

type uscita = { colore_corrente : colore; chiave_selezionata : string option }
type t

val crea : unit -> t

(** [applica stato evento] restituisce il nuovo stato e l'uscita al timestamp
    dell'evento. Solleva [Invalid_argument] per timestamp decrescenti,
    sequenze vuote, canali fuori da 0..255, durate non positive o somma
    delle durate dei passi superiore a [Int64.max_int]. *)
val applica : t -> evento -> t * uscita
