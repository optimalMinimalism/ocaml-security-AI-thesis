val init : string -> unit
val load : string -> Model.t
val save : string -> Model.t -> unit
val job_dir : string -> string -> string
val ensure_job_dir : string -> string -> unit
val atomic_json : string -> Yojson.Safe.t -> unit
val sync_dir : string -> unit
