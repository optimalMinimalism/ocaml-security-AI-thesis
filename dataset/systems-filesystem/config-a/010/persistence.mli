val init : string -> unit
val load : string -> Model.job list
val save : string -> Model.job list -> unit
val ensure_dir : string -> unit
val atomic_json : string -> Yojson.Safe.t -> unit
