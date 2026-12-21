type config = { inattivita_ms : int64 }

type evento =
  | Blocco of int64 * bytes
  | Tick of int64
  | Azzera

type messaggio = { canale : int; payload : bytes }

type statistiche = {
  messaggi_emessi : int64;
  byte_scartati : int64;
  scadenze : int64;
}

type t

(** La configurazione deve indicare un limite strettamente positivo. *)
val crea : config -> t

(** Restituisce un nuovo stato e i messaggi completati dall'evento. I timestamp
    degli eventi Blocco e Tick devono essere non decrescenti. *)
val applica : t -> evento -> t * messaggio list
val statistiche : t -> statistiche
val parziale : t -> bool
