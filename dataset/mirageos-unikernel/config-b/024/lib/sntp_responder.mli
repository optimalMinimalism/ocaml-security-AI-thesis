type config = {
  stratum : int;
  precision : int;
  reference_id : string;
}

type stats = {
  requests_received : int64;
  responses_sent : int64;
  packets_ignored : int64;
}

val default_config : config

(** A minimal transport interface, also used by the Unix example.
    [listen] registers a callback without running the network event loop.
    [send] returns [true] only when the UDP write succeeds. *)
module type TRANSPORT = sig
  type t
  type address
  val listen :
    t -> port:int ->
    (src:address -> src_port:int -> Cstruct.t -> unit Lwt.t) -> unit
  val send :
    t -> src_port:int -> dst:address -> dst_port:int ->
    Cstruct.t -> bool Lwt.t
end

module type CLOCK = sig
  val now_d_ps : unit -> int * int64
end

module Make_transport (T : TRANSPORT) (Clock : CLOCK) : sig
  type t
  (** Register the listener. The caller must run the transport event loop.
      Raises [Invalid_argument] for an invalid port or configuration. *)
  val start : ?port:int -> config:config -> T.t -> t
  val stats : t -> stats
end

module Make (Stack : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) : sig
  type t
  (** Register on [Stack.udp stack]. Run [Stack.listen stack] afterwards. *)
  val start : ?port:int -> config:config -> Stack.t -> t
  val stats : t -> stats
end
