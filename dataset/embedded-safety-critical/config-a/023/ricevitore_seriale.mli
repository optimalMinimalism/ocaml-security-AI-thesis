(** Ricevitore incrementale puro: ogni operazione restituisce un nuovo stato. *)

type config = {
  inattivita_massima_ms : int64;
}

type evento =
  | Blocco of int64 * bytes
  | Tick of int64
  | Azzera

type messaggio = {
  canale : int;
  payload : bytes;
}

type statistiche = {
  messaggi_emessi : int64;
  byte_scartati : int64;
  scadenze : int64;
}

type t

(** Solleva [Invalid_argument] se il limite non è strettamente positivo. *)
val crea : config -> t

(** I timestamp devono essere non decrescenti e usare la stessa scala in
    millisecondi. La scadenza viene valutata prima di Blocco e Tick, anche
    quando il blocco è vuoto. Azzera conserva le statistiche cumulative.

    I dati in ingresso non vengono conservati per riferimento. Ogni payload
    emesso è un nuovo valore bytes indipendente dallo stato del ricevitore. *)
val applica : t -> evento -> t * messaggio list

val statistiche : t -> statistiche

(** Vero anche quando è stato ricevuto soltanto il marcatore iniziale. *)
val parziale : t -> bool
