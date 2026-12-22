type episode = {
  id : string;
  title : string;
  duration_seconds : int;
}

(** Installa il catalogo e azzera progressi e contatore globale.
    Da chiamare prima di avviare il server. Solleva Invalid_argument
    per identificativi vuoti o duplicati e durate non positive. *)
val initialize : episode list -> unit

(** Rotte da eseguire sul singolo event loop Dream del server. *)
val routes : unit -> Dream.route list
