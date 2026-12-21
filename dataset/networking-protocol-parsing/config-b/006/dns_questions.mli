(** DNS header fields. [flags] contains the complete 16-bit flags field. *)
type header = {
  id : int;
  flags : int;
  qdcount : int;
  ancount : int;
  nscount : int;
  arcount : int;
}

(** Labels contain the original bytes, without length octets. The root is [[]]. *)
type question = {
  name : string list;
  qtype : int;
  qclass : int;
}

type message = {
  header : header;
  questions : question list;
  (** Offset immediately after the question section. *)
  final_offset : int;
}

type error_reason =
  | Incomplete of string
  | Unsupported_label of int
  | Compression_cycle

type parse_error = {
  (** Offset at which the error was detected, measured from the message start. *)
  offset : int;
  reason : error_reason;
}

(** Parse a DNS header and exactly [qdcount] questions. Subsequent bytes are
    not interpreted. Compression targets are offsets from the message start. *)
val parse : string -> (message, parse_error) result
