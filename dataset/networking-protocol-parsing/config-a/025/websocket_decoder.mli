(** Decoder incrementale di una sola direzione WebSocket, senza estensioni.
    Testo e motivi Close sono byte: non viene validato UTF-8 né il registro
    dei codici Close. Sono accettati frame mascherati e non mascherati.
    Un decoder non deve essere usato contemporaneamente da più domini. *)

type message_type = Text | Binary

type event =
  | Message of message_type * string
  | Ping of string
  | Pong of string
  | Close of { code : int option; reason : string }

type error_kind =
  | Reserved_bits
  | Unsupported_opcode of int
  | Fragmented_control
  | Control_payload_too_large
  | Unexpected_continuation
  | Message_already_open
  | Invalid_64_bit_length
  | Nonminimal_length
  | Length_not_representable
  | Message_too_large
  | Invalid_close_payload
  | Incomplete_frame
  | Unfinished_message

type error = { offset : int; kind : error_kind }

type status = Open | Closed | Finished | Failed of error

type state = {
  status : status;
  offset : int;
  frame_in_progress : bool;
  message_in_progress : bool;
}
(** [offset] conta i byte consumati dall'ultimo reset. Byte ignorati dopo
    Close, finish o errore non vengono consumati. *)

type outcome = { events : event list; error : error option }

type t
val create : unit -> t
val feed : t -> string -> outcome
(** Restituisce gli eventi completati, anche se un byte successivo della
    stessa chiamata causa un errore. Dopo errore restituisce sempre lo stesso
    errore terminale. Gli offset sono assoluti, a partire da zero. *)
val finish : t -> outcome
(** Un EOF incompleto usa come offset il numero di byte ricevuti. Un frame
    incompleto ha precedenza su un messaggio frammentato ancora aperto.
    Le chiamate ripetute non riemettono eventi. *)
val reset : t -> unit
val state : t -> state
