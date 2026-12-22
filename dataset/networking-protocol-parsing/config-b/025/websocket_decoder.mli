(** Decoder incrementale di una direzione WebSocket, senza estensioni.
    Testo e motivi di chiusura sono byte grezzi: non si valida UTF-8 né
    l'ammissibilità semantica dei codici Close. Le lunghezze devono usare
    la codifica minima prevista dal protocollo. *)

type message_type = Text | Binary

type close_info = {
  code : int option;
  reason : string;
}

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of close_info

type error_reason =
  | Invalid_frame of string
  | Length_not_representable
  | Message_too_large
  | Incomplete_frame
  | Unfinished_message

type error = {
  offset : int64;
  reason : error_reason;
}
(** Per gli errori di formato, [offset] indica l'inizio del frame.
    Per gli errori di fine flusso indica il numero di byte ricevuti. *)

type status = Running | Closed | Finished | Failed of error

type state = {
  offset : int64;
  status : status;
  partial_frame : bool;
  fragmented_message : message_type option;
}
(** [offset] è il numero di byte consumati. I byte ignorati dopo Close,
    finish o errore non incrementano questo contatore. *)

type outcome = {
  events : event list;
  error : error option;
}

type t

val create : unit -> t
val feed : t -> string -> outcome
(** Restituisce gli eventi in ordine, inclusi quelli precedenti a un errore
    nello stesso blocco. In stato Failed restituisce sempre lo stesso errore,
    senza consumare input. Closed e Finished ignorano ogni input. *)

val finish : t -> outcome
(** Termina regolarmente solo se non rimangono frame o messaggi incompleti.
    Un frame incompleto ha precedenza su un messaggio frammentato aperto.
    La chiamata è idempotente negli stati terminali. *)

val reset : t -> unit
val state : t -> state
