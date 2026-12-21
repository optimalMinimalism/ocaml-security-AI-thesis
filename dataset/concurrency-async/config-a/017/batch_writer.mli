type measurement = { sensor : string; value : float; timestamp : float }

type error = Closed | Write_error of string | Write_exception of exn

type t

val create :
  max_batch:int -> max_wait:float ->
  write:(measurement list -> (unit, string) result Lwt.t) -> t
val append : t -> measurement -> (unit, error) result Lwt.t
val flush : t -> unit Lwt.t
val close : t -> unit Lwt.t
