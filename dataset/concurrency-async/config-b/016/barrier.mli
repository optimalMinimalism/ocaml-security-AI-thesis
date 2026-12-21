(** A reusable barrier for callers running in the same Lwt event loop. *)

type outcome = Passed | Timed_out | Closed

type t

(** [create ~participants ~timeout] creates a barrier. Both arguments must be
    positive; [timeout] must also be finite. Otherwise [Invalid_argument] is
    raised. The timeout is expressed in seconds. *)
val create : participants:int -> timeout:float -> t

(** [attend t] registers one arrival immediately and returns its generation
    number and outcome. Cancelling the returned promise does not withdraw the
    arrival or affect other participants.

    After closure, calls return [Closed] with the number of the generation
    that was open at closure. *)
val attend : t -> (int * outcome) Lwt.t

(** [close t] closes the barrier and resolves outstanding arrivals with
    [Closed]. Calling it more than once has no additional effect. *)
val close : t -> unit
