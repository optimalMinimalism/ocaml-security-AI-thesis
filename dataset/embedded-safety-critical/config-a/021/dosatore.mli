(** Controllore puro e deterministico: gli effetti devono essere eseguiti
    dal chiamante nell'ordine restituito. *)

type config = {
  numeratore : int;
  denominatore : int;
}
(** Rapporto impulsi/ml; entrambi i valori devono essere positivi. *)

type evento = Avvia of int | Impulsi of int | Annulla

type stato = Inattivo | Erogazione | Terminata

type motivo = Completata | Annullata

type fotografia = {
  stato : stato;
  impulsi_accumulati : int64;
  volume_erogato_ml : float;
  volume_richiesto_ml : int option;
  impulsi_obiettivo : int64 option;
  motivo : motivo option;
}

type effetto =
  | Apri_valvola
  | Chiudi_valvola
  | Dose_conclusa of fotografia
  | Avvio_rifiutato

 type t

val crea : config -> t
(** Solleva [Invalid_argument] per configurazioni non positive. *)

val applica : t -> evento -> t * effetto list
(** [Avvia] durante un'erogazione restituisce [Avvio_rifiutato].
    Un volume non positivo o un conteggio negativo solleva
    [Invalid_argument], anche quando l'evento sarebbe ignorato o rifiutato.
    Gli impulsi non negativi fuori dall'erogazione vengono ignorati.

    La conclusione restituisce, nell'ordine, [Chiudi_valvola] e
    [Dose_conclusa fotografia_finale]. L'annullamento fuori
    dall'erogazione non produce effetti.

    Se l'obiettivo o il nuovo conteggio cumulativo non sono rappresentabili
    con [int64], solleva [Invalid_argument]. Nessuno stato viene modificato
    e nessun effetto viene prodotto in caso di eccezione. *)

val fotografia : t -> fotografia
