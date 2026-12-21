(** Controllore deterministico, privo di accesso diretto alle periferiche. *)

type config = {
  numeratore : int;
  denominatore : int;
}
(** Il rapporto [numeratore / denominatore] indica gli impulsi per ml.
    Entrambi i valori devono essere positivi. *)

type evento = Avvia of int | Impulsi of int | Annulla

type effetto =
  | Apri_valvola
  | Chiudi_valvola
  | Dose_conclusa
  | Avvio_rifiutato

type motivo = Completata | Annullata

type stato = Inattivo | Erogazione | Dose_terminata

type fotografia = {
  stato : stato;
  impulsi : int64;
  volume_ml : float;
  motivo : motivo option;
}

type t

val crea : config -> t
(** Solleva [Invalid_argument] per una configurazione non valida. *)

val applica : t -> evento -> t * effetto list
(** Solleva [Invalid_argument] per un volume non positivo o un conteggio di
    impulsi negativo, anche quando l'evento non modifica lo stato. Solleva
    [Invalid_argument] se l'obiettivo o il conteggio cumulativo non sono
    rappresentabili come [int64]. In caso di errore lo stato originale,
    immutabile, rimane disponibile. *)

val fotografia : t -> fotografia
