(** Load and validate configuration. Call before [routes].
    Raises [Invalid_argument] for invalid configuration. *)
val load_config : string -> unit

(** Routes capture the loaded configuration; quotes are never stored. *)
val routes : unit -> Dream.route list
