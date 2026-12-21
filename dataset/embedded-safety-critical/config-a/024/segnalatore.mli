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
  | Attiva of { istante_ms : int64; segnalazione : segnalazione }
  | Rimuovi of { istante_ms : int64; chiave : string }
  | Aggiorna of int64

type uscita = {
  colore : colore;
  chiave : string option;
}

(** Stato immutabile del gestore. *)
type t

val crea : unit -> t

(** [applica stato evento] elimina le segnalazioni scadute, applica il
    comando e calcola l'uscita al timestamp dell'evento.

    La sequenza deve essere non vuota, i canali RGB compresi tra 0 e 255
    e tutte le durate strettamente positive. I timestamp devono essere
    non decrescenti rispetto agli eventi precedentemente applicati.

    Una nuova attivazione sostituisce quella con la stessa chiave.
    A pari priorita prevale l'ultima attivazione elaborata, anche quando
    piu attivazioni condividono lo stesso timestamp.

    Solleva [Invalid_argument] per input non validi. Lo stato originale
    rimane utilizzabile anche in caso di eccezione. *)
val applica : t -> evento -> t * uscita
