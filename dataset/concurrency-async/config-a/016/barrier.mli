type outcome = Passed | Timed_out | Closed

type t

(** [create n timeout] creates a barrier for [n] participants per
    generation. [timeout] is measured in seconds. Raises [Invalid_argument]
    if [n <= 0] or [timeout] is not positive and finite. *)
val create : int -> float -> t

(** [attend t] joins the current generation. Cancelling the returned promise
    does not withdraw the participant from its generation. After closure,
    calls return [Closed] with the number of the generation that was current
    when the barrier was closed. *)
val attend : t -> (int * outcome) Lwt.t

(** [close t] is idempotent and completes the current generation with
    [Closed]. All operations must run on the same Lwt event loop. *)
val close : t -> unit
