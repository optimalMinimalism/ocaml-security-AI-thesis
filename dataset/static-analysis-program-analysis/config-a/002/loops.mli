(** Analyze the reachable control-flow graph.
    Raises [Invalid_argument] for malformed input. *)
val analyze : Yojson.Basic.t -> Yojson.Basic.t
