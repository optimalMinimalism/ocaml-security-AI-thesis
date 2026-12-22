(** Analisi del blocco iniziale di un messaggio SIP/2.0.
    Richiede terminatori CRLF. Non interpreta URI, frase descrittiva o corpo. *)

type request_line = {
  method_ : string;
  uri : string;
}

type status_line = {
  status_code : int;
  reason_phrase : string;
}

type start_line =
  | Request of request_line
  | Response of status_line

type header = {
  name : string;
  value : string;
}

type message = {
  start_line : start_line;
  headers : header list;
  rest : string;
}

type error = {
  line : int;
  description : string;
}

val parse : string -> (message, error) result
(** Conserva ordine e duplicati. [rest] contiene esattamente tutti i byte dopo
    la riga vuota, senza applicare Content-Length. Gli errori indicano la
    riga fisica, numerata da uno. *)

val find_all : message -> string -> string list
(** Cerca senza distinzione tra maiuscole e minuscole ASCII, espandendo anche
    gli alias compatti. Restituisce i valori nell'ordine originale. *)
