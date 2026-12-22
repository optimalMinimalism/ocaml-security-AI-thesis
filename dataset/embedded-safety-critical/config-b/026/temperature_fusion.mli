(** Fusione di tre sonde. Richiede OCaml 5.x e solo la libreria standard.
    Le operazioni sullo stesso stato devono essere serializzate. *)

type probe = A | B | C

type result =
  | Available of { temperature : float; probes : probe list }
  | Insufficient of { probes : probe list }

type t

val create : max_age_ms:int -> t
(** Crea uno stato vuoto. Solleva [Invalid_argument] per durate negative. *)

val update : t -> probe:probe -> at_ms:int64 -> temperature:float -> unit
(** Sostituisce l'ultima lettura della sonda.
    La temperatura deve essere finita. *)

val estimate : t -> at_ms:int64 -> result
(** Considera valide anche le letture con eta' uguale alla durata massima.
    Restituisce la mediana con tre sonde, la media con due, altrimenti
    [Insufficient]. Gli identificativi sono sempre ordinati A, B, C e
    comprendono tutte e sole le sonde con letture valide.

    Gli istanti di tutte le chiamate [update] ed [estimate] sul medesimo
    stato devono essere non decrescenti; sono ammessi istanti uguali.
    Gli istanti sono millisecondi int64, anche negativi. *)
