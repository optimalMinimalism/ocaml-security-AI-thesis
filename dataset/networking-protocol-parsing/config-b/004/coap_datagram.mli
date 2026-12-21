(** Decodifica di un singolo datagramma CoAP versione 1.
    Stringhe, token, valori delle opzioni e payload sono sequenze binarie. *)

type option_field = Delta | Length

type coap_option = {
  number : int;
  value : string;
}

type message = {
  version : int;
  typ : int;
  code : int;
  message_id : int;
  token : string;
  options : coap_option list;
  payload : string option;
}

type error_reason =
  | Incomplete_header of { available : int }
  | Unsupported_version of int
  | Invalid_token_length of int
  | Incomplete_token of { expected : int; available : int }
  | Incomplete_option_extension of {
      field : option_field;
      expected : int;
      available : int;
    }
  | Reserved_nibble of option_field
  | Incomplete_option_value of { expected : int; available : int }
  | Option_number_overflow
  | Payload_marker_without_payload

type parse_error = {
  offset : int;
  reason : error_reason;
}

(** [parse bytes] conserva ordine e ripetizioni delle opzioni.
    Gli offset sono indici di byte a partire da zero. Per dati incompleti,
    l'offset indica il primo byte mancante (la lunghezza del datagramma).
    Per gli altri errori indica il byte che causa l'errore.
    Non vengono applicati vincoli applicativi sui codici o sulle opzioni. *)
val parse : string -> (message, parse_error) result
