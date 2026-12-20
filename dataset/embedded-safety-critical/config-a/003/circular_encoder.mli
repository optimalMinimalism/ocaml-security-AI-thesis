(** Ricostruzione di posizione e velocità da un contatore circolare.
    Gli stati sono immutabili: un errore non modifica lo stato ricevuto. *)

type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_modulus of int
  | Invalid_scale of float
  | Invalid_window_us of int64
  | Raw_out_of_range of int
  | Non_increasing_timestamp of { previous : int64; received : int64 }
  | Zero_before_first_sample
  | Arithmetic_overflow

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
(** Il primo campione produce spostamento e posizione zero.
    Gli spostamenti seguono il percorso più breve, positivo in caso di parità.
    La finestra temporale comprende entrambi gli estremi.
    La velocità è None quando rimane un solo campione.
    Arithmetic_overflow segnala operazioni sui conteggi fuori da int64. *)

val zero : t -> position:int64 -> (t, error) result
(** Assegna la posizione al timestamp dell'ultimo campione, conservando
    la lettura grezza e solo questo riferimento nella finestra. *)
