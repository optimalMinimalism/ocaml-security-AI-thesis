(** Le etichette sono stringhe di byte originali; la radice è [[]]. *)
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
  qtype : int;
  qclass : int;
}

type message = {
  header : header;
  questions : question list;
  final_offset : int;
}

type error_reason =
  | Incomplete_data
  | Unsupported_label
  | Cyclic_reference

type parse_error = {
  offset : int;
  reason : error_reason;
}

(** [parse data] legge l'intestazione e la sezione domande. I byte
    successivi non vengono interpretati. L'offset di un errore individua
    il byte richiesto, il prefisso non supportato o il riferimento ciclico. *)
val parse : string -> (message, parse_error) result
