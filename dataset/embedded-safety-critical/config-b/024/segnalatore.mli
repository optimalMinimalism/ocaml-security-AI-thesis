(** Gestore funzionale di segnalazioni RGB. Non esegue operazioni sul driver. *)

type colore = { r : int; g : int; b : int }

type passo = {
  colore : colore;
  durata_ms : int64;
}

type segnalazione = {
  chiave : string;
  priorita : int;
  sequenza : passo list;
  durata_totale_ms : int64 option;
}

type evento =
  | Attiva of int64 * segnalazione
  | Rimuovi of int64 * string
  | Aggiorna of int64

type uscita = {
  colore : colore;
  chiave : string option;
}

type t

val crea : unit -> t

val applica : t -> evento -> t * uscita
(** I timestamp sono millisecondi int64, anche negativi, non decrescenti.
    Ogni attivazione sostituisce la stessa chiave e riavvia la sequenza.
    A pari priorita prevale l'ultima attivazione elaborata, anche se i
    timestamp coincidono. Le segnalazioni nascoste continuano a decorrere.

    Ogni passo include l'istante iniziale ed esclude quello finale.
    La scadenza totale esclude esattamente il suo istante finale.

    Solleva [Invalid_argument] per timestamp decrescenti, sequenza vuota,
    canali fuori da 0..255 o durate non positive. Lo stato passato resta
    invariato, anche in caso di errore. *)
