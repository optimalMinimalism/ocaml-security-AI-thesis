(** Fusione delle ultime letture di tre sonde. *)

type probe = A | B | C

type result =
  | Available of { temperature : float; probes : probe list }
  | Insufficient of { probes : probe list }

type t

(** [create ~max_age_ms] crea un componente con durata massima delle
    letture in millisecondi. Solleva [Invalid_argument] se negativa. *)
val create : max_age_ms:int -> t

(** [update t probe ~timestamp_ms ~temperature] registra una lettura.
    Gli istanti di update ed estimate sullo stesso componente devono essere
    non decrescenti e le temperature devono essere finite. *)
val update : t -> probe -> timestamp_ms:int64 -> temperature:float -> unit

(** [estimate t ~timestamp_ms] usa le letture di età non superiore alla
    durata configurata. Le sonde restituite sono ordinate A, B, C. *)
val estimate : t -> timestamp_ms:int64 -> result
