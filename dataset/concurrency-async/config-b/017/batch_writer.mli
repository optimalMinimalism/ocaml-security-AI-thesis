type measurement = { sensor : string; value : float; timestamp : float }

type error = Closed | Write_error of string | Write_exception of exn

type t

(** [create ~max_batch ~max_wait ~write] creates a writer. Both limits must
    be positive, and [max_wait] must be finite. *)
val create :
  max_batch:int ->
  max_wait:float ->
  write:(measurement list -> (unit, string) result Lwt.t) ->
  t

(** The returned promise resolves when the measurement's batch finishes.
    Cancelling a returned promise does not cancel the accepted measurement. *)
val append : t -> measurement -> (unit, error) result Lwt.t

(** Wait for all measurements accepted before this call, including failures.
    Later measurements need not be complete when the promise resolves. *)
val flush : t -> unit Lwt.t

(** Reject further appends and wait for the final drain. Idempotent. *)
val close : t -> unit Lwt.t
