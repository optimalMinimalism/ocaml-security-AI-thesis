type episode = {
  id : string;
  title : string;
  duration_seconds : int;
}

(** Installa il catalogo e azzera tutti i progressi e il contatore globale.
    Da chiamare prima di avviare il server.
    Solleva Invalid_argument per ID vuoti, duplicati o durate non positive. *)
val initialize : episode list -> unit

(** Rotte HTTP che condividono il catalogo e lo stato in memoria del modulo. *)
val routes : unit -> Dream.route list
