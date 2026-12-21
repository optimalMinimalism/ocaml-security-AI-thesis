(** Decodifica dell'intestazione e della sezione domande di un messaggio DNS.
    Gli offset sono relativi all'inizio della stringa ricevuta. *)

type header = {
  id : int;
  flags : int;
  qdcount : int;
  ancount : int;
  nscount : int;
  arcount : int;
}

type question = {
  (** Etichette binarie senza conversioni; [] rappresenta la radice. *)
  name : string list;
  qtype : int;
  qclass : int;
}

type message = {
  header : header;
  questions : question list;
  (** Offset immediatamente successivo alla sezione domande. *)
  final_offset : int;
}

type error_reason =
  | Incomplete_data of { needed : int; available : int }
  | Unsupported_label of int
  | Cyclic_reference

type parse_error = {
  offset : int;
  reason : error_reason;
}

(** [parse bytes] legge esattamente [QDCOUNT] domande.
    Le sezioni successive non vengono interpretate. I puntatori possono
    riferirsi a qualsiasi offset presente nel messaggio. Una destinazione
    fuori dalla stringa produce [Incomplete_data].

    In [Incomplete_data], [needed] indica il numero di byte richiesti
    a partire da [offset] e [available] quelli effettivamente disponibili.
    [Unsupported_label] contiene l'ottetto iniziale non supportato.
    [Cyclic_reference] indica un offset già visitato nello stesso nome. *)
val parse : string -> (message, parse_error) result
