(** Fusione delle ultime letture di tre sonde. Usa soltanto Stdlib.
    Gli istanti sono millisecondi int64, anche negativi, in ordine
    temporale non decrescente tra tutte le chiamate update ed estimate.
    Le operazioni su una stessa istanza devono essere serializzate. *)

type probe = A | B | C

type result =
  | Available of { temperature : float; probes : probe list }
  | Insufficient of { probes : probe list }

(** Le liste di sonde sono sempre ordinate A, B, C. *)
type t

(** [create ~max_age_ms] crea un'istanza senza letture.
    Solleva Invalid_argument se max_age_ms è negativo. *)
val create : max_age_ms:int -> t

(** Sostituisce l'ultima lettura della sonda, anche a parità di istante.
    Solleva Invalid_argument per temperature non finite o per un istante
    precedente a quello dell'ultima operazione update o estimate.
    In caso di errore, lo stato non cambia. *)
val update : t -> probe -> at_ms:int64 -> temperature:float -> unit

(** Include le letture con età compresa tra zero e max_age_ms, estremi
    inclusi. Restituisce la mediana con tre letture, la media con due,
    oppure Insufficient con le sonde ancora valide.
    Non elimina le letture scadute.
    Solleva Invalid_argument per un istante precedente a quello
    dell'ultima operazione update o estimate. *)
val estimate : t -> at_ms:int64 -> result
