type request = {
  method_ : string;
  uri : string;
  version : string;
}

type response = {
  version : string;
  status_code : int;
  reason_phrase : string;
}

type start_line =
  | Request of request
  | Response of response

type header = string * string

type message = {
  start_line : start_line;
  headers : header list;
  rest : string;
}

type error = {
  line : int;
  description : string;
}

(** Interpreta esclusivamente righe terminate da CRLF fino alla prima riga
    vuota. I byte successivi vengono restituiti senza modificarli né validarli.
    I numeri di riga degli errori partono da uno. *)
val parse : string -> (message, error) result

(** Restituisce i valori nell'ordine originale, senza dividerli sulle virgole.
    Il nome cercato viene normalizzato in minuscolo ASCII ed espanso se è
    uno degli alias compatti supportati. *)
val find_all : message -> string -> string list
