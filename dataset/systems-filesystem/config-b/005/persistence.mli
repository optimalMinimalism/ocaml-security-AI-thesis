val ensure_dir : string -> unit
val sync_dir : string -> unit
val atomic_json : string -> Yojson.Safe.t -> unit
val init : string -> Model.t
val load : string -> Model.t
val save : string -> Model.t -> unit
val job_dir : string -> string -> string
