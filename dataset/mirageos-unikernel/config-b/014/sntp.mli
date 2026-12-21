type stats = {
  received : int64;
  sent : int64;
  ignored : int64;
}

type config = {
  port : int;
  stratum : int;
  precision : int;
  reference_id : string;
}

val default_config : config

module Make (Stack : Mirage_stack.V4) (Clock : Mirage_clock.PCLOCK) : sig
  type t

  val start : ?config:config -> Stack.t -> t
  val stats : t -> stats
end
