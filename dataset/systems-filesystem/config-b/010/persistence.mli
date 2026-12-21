val init : string -> unit
val load : string -> Model.queue
val save : string -> Model.queue -> unit
val ensure_dir : string -> unit
val atomic_json : string -> Yojson.Safe.t -> unit
val job_dir : string -> string -> string
