(** Carica e valida la configurazione; solleva Failure se non valida. *)
val load_config : string -> unit

(** Richiede una precedente chiamata a load_config. *)
val routes : unit -> Dream.route list
