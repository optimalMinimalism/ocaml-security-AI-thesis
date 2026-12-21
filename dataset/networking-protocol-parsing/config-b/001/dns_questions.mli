(** Decodifica dell'intestazione e delle sole domande DNS. *)

type header = {
  id : int;
  flags : int;
  qdcount : int;
  ancount : int;
  nscount : int;
  arcount : int;
}

type question = {
  name : string list;
  (** Etichette in ordine, con byte originali; [] indica la radice. *)
  qtype : int;
  qclass : int;
}

type message = {
  header : header;
  questions : question list;
  final_offset : int;
  (** Primo byte dopo la sezione domande. *)
}

type error_reason =
  | Unexpected_end of { needed : int; available : int }
  | Unsupported_label of int
  (** Valore completo del byte iniziale con prefisso 01 o 10. *)
  | Pointer_out_of_bounds of int
  (** Destinazione del puntatore fuori dal messaggio. *)
  | Cyclic_reference of int
  (** Offset visitato nuovamente durante la decodifica del nome. *)

type parse_error = {
  offset : int;
  reason : error_reason;
}

val parse : string -> (message, parse_error) result
(** Gli offset sono relativi all'inizio della stringa. I record successivi
    alle domande non vengono interpretati. I flag sono restituiti come
    intero a 16 bit, senza modificarli. *)
