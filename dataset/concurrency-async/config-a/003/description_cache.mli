(** Cache per fiber Lwt eseguiti nello stesso dominio.
    I chiamanti non devono cancellare le promesse restituite. *)
type t

(** [create ~ttl ~now ~load] crea una cache.
    [ttl] deve essere strettamente positivo; altrimenti viene sollevata
    [Invalid_argument]. [now] deve essere un orologio non decrescente. *)
val create :
  ttl:float ->
  now:(unit -> float) ->
  load:(string -> string Lwt.t) ->
  t

(** Restituisce un valore valido oppure condivide il caricamento in corso.
    Gli errori del caricatore non vengono memorizzati. *)
val get : t -> string -> string Lwt.t
