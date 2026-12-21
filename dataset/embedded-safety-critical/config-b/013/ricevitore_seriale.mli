(** Ricostruzione di messaggi seriali senza I/O. I timestamp, in millisecondi,
    devono essere non decrescenti tra gli eventi [Blocco] e [Tick]. *)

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

(** Solleva [Invalid_argument] se il limite non è positivo. *)
val crea : config -> t

(** Restituisce un nuovo stato e i messaggi completati, nell'ordine ricevuto.
    Gli stati precedenti restano utilizzabili indipendentemente. *)
val applica : t -> evento -> t * messaggio list

val statistiche : t -> statistiche
val parziale : t -> bool
