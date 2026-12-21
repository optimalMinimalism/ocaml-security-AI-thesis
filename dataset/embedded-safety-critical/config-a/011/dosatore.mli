(** Rapporto tra impulsi e millilitri: numeratore / denominatore. *)
type config = { numeratore : int; denominatore : int }

type evento = Avvia of int | Impulsi of int | Annulla

type effetto = Apri_valvola | Chiudi_valvola | Dose_conclusa | Avvio_rifiutato

type motivo = Completata | Annullata

type stato = Inattivo | Erogazione | Terminata of motivo

type fotografia = {
  stato : stato;
  impulsi : int64;
  volume_ml : float;
}

type t

(** Solleva [Invalid_argument] se il rapporto non è positivo. *)
val crea : config -> t

(** Solleva [Invalid_argument] per volumi non positivi, conteggi negativi
    o risultati non rappresentabili come [int64]. In caso di eccezione,
    lo stato originale rimane invariato. *)
val applica : t -> evento -> t * effetto list

val fotografia : t -> fotografia
