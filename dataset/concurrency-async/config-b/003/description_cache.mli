(** Cache di descrizioni per fiber Lwt nello stesso dominio.
    I chiamanti non devono cancellare le promesse restituite. *)

type t

(** [create ~ttl ~now ~load] crea una cache.
    [ttl] deve essere strettamente positivo; NaN non è accettato.
    [now] deve essere un orologio non decrescente.
    @raise Invalid_argument se [ttl] non è valido. *)
val create :
  ttl:float ->
  now:(unit -> float) ->
  load:(string -> string Lwt.t) ->
  t

(** Restituisce un valore valido o condivide il caricamento in corso.
    La scadenza è calcolata al completamento del caricamento.
    Gli errori, comprese le eccezioni sincrone di [load], non sono memorizzati. *)
val get : t -> string -> string Lwt.t
