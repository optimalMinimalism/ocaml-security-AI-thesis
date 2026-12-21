(** Ricostruzione di messaggi seriali senza accesso a dispositivi reali.
    Gli stati sono persistenti: [applica] non modifica lo stato ricevuto.
    I buffer degli eventi non vengono conservati. *)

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

(** Solleva [Invalid_argument] se il limite non è strettamente positivo. *)
val crea : config -> t

(** I timestamp devono essere non decrescenti.
    Prima di ogni [Blocco] o [Tick] viene valutata la scadenza.
    [Azzera] scarta il parziale senza azzerare le statistiche.
    I contatori int64 seguono l'aritmetica modulare di OCaml. *)
val applica : t -> evento -> t * messaggio list

val statistiche : t -> statistiche
val parziale : t -> bool
