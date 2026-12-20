(** Ricostruzione funzionale di un encoder circolare.
    Gli stati sono immutabili: un errore non modifica lo stato originale. *)

type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_modulus of int
  | Invalid_scale of float
  | Invalid_window of int64
  | Raw_out_of_range of int
  | Non_increasing_timestamp of { previous : int64; received : int64 }
  | Zero_before_first_sample
  | Count_overflow
  | Time_span_overflow

type measurement = {
  displacement : int64;
  position : int64;
  physical_position : float;
  velocity : float option;
}

type t

val create : config -> (t, error) result
(** Richiede modulus >= 2, scale finito e positivo, window_us > 0. *)

val sample :
  t -> timestamp_us:int64 -> raw:int -> (t * measurement, error) result
(** Il primo campione produce posizione e spostamento zero, velocità None.
    I successivi usano il percorso più breve, positivo in caso di parità.
    La finestra include il limite inferiore; i timestamp possono essere
    negativi, ma devono crescere strettamente.

    Count_overflow segnala posizioni o differenze di posizione non
    rappresentabili in int64; Time_span_overflow segnala intervalli temporali
    non rappresentabili in int64. Le uscite fisiche seguono l'aritmetica
    float IEEE: valori estremi possono produrre infinito. *)

val zero : t -> position:int64 -> (t, error) result
(** Assegna la posizione all'istante dell'ultimo campione, conserva il grezzo
    e sostituisce la finestra con quel solo riferimento. *)
