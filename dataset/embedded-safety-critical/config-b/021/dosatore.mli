(** Macchina a stati pura: nessun accesso alle periferiche. *)

type config = {
  impulsi_numeratore : int;
  impulsi_denominatore : int;
}

type evento = Avvia of int | Impulsi of int | Annulla

type effetto =
  | Apri_valvola
  | Chiudi_valvola
  | Dose_conclusa
  | Avvio_rifiutato

type stato = Inattivo | Erogazione | Dose_terminata

type motivo = Completata | Annullata

type fotografia = {
  stato : stato;
  conteggio : int64;
  volume_erogato_ml : float;
  motivo : motivo option;
}

type t

(** Entrambi i termini del rapporto devono essere positivi.
    Altrimenti solleva [Invalid_argument]. *)
val crea : config -> t

(** Restituisce il nuovo stato e gli effetti nell'ordine di esecuzione.
    Un avvio valido durante l'erogazione produce solo [Avvio_rifiutato].
    Un avvio accettato azzera il conteggio della dose precedente.
    Alla conclusione gli effetti sono [Chiudi_valvola; Dose_conclusa].

    Volumi non positivi e conteggi negativi sollevano [Invalid_argument],
    anche fuori dall'erogazione. Obiettivi o conteggi cumulativi non
    rappresentabili come int64 positivo sollevano [Invalid_argument].
    Il valore di stato originario rimane sempre invariato. *)
val applica : t -> evento -> t * effetto list

(** Il volume include tutti gli impulsi dell'ultimo evento, anche oltre
    l'obiettivo. La conversione in float può introdurre arrotondamenti. *)
val fotografia : t -> fotografia
