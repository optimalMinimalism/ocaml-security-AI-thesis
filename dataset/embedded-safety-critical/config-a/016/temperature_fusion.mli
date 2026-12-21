type probe = A | B | C

type result =
  | Available of { temperature : float; probes : probe list }
  | Insufficient of { probes : probe list }

type t

(** [create ~max_age_ms] creates a fusion component. The maximum age is
    expressed in milliseconds and must be non-negative. *)
val create : max_age_ms:int -> t

(** [update t probe ~timestamp_ms ~temperature] records a reading.
    Temperatures must be finite. Updates and estimates must be presented
    in non-decreasing timestamp order. *)
val update : t -> probe -> timestamp_ms:int64 -> temperature:float -> unit

(** [estimate t ~timestamp_ms] returns the estimate at the given instant.
    A reading remains available when its age equals the maximum age. *)
val estimate : t -> timestamp_ms:int64 -> result
