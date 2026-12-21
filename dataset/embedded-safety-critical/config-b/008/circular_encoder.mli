(** Ricostruzione di posizione e velocità da un contatore circolare. *)

type config = {
  modulus : int;
  scale : float;
  window_us : int64;
}

type error =
  | Invalid_modulus
  | Invalid_scale
  | Invalid_window
  | Raw_out_of_range
  | Non_increasing_timestamp
  | Zero_before_first_sample

type measurement = {
  displacement : int64;
  position : int64;
  physical_position : float;
  velocity : float option;
}

type t

(** Crea uno stato vuoto dopo aver validato la configurazione. *)
val create : config -> (t, error) result

(** Aggiunge un campione. In caso di errore lo stato non cambia.
    I conteggi e le differenze temporali devono rientrare in int64. *)
val sample : t -> timestamp:int64 -> raw:int -> (measurement, error) result

(** Imposta la posizione all'istante dell'ultimo campione e riavvia
    la finestra della velocità, conservando l'ultima lettura grezza. *)
val zero : t -> position:int64 -> (unit, error) result
