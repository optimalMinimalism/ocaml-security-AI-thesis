type t

val create :
  ttl:float ->
  now:(unit -> float) ->
  load:(string -> string Lwt.t) ->
  t

val get : t -> string -> string Lwt.t
