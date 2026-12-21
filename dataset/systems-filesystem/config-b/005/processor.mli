type result = { queue : Model.t; selected : string option; copied : bool }

(** Continua il lavoro running oppure seleziona il primo pending eseguibile.
    Registra al massimo una copia. Gli errori di I/O dei metadati si propagano. *)
val step : string -> Model.t -> result
