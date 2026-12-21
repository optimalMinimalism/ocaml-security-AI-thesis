(** Decodifica strutturale di un singolo datagramma CoAP versione 1.
    Token, valori delle opzioni e payload sono stringhe binarie. *)

type coap_option = {
  number : int;
  value : string;
}

type message = {
  version : int;
  message_type : int;
  code : int;
  message_id : int;
  token : string;
  options : coap_option list;
  payload : string option;
}

type option_field = Delta | Length

type error_reason =
  | Incomplete_header of { available : int }
  | Unsupported_version of int
  | Invalid_token_length of int
  | Incomplete_token of { expected : int; available : int }
  | Reserved_nibble of option_field
  | Incomplete_option_extension of {
      field : option_field;
      expected : int;
      available : int;
    }
  | Incomplete_option_value of { expected : int; available : int }
  | Option_number_overflow
  | Payload_marker_without_payload

(** Offset in byte, a partire da zero.
    Per dati incompleti indica l'inizio del campo incompleto, salvo
    l'intestazione: in quel caso indica il primo byte mancante.
    Per nibble riservati indica il byte di intestazione dell'opzione. *)
type parse_error = {
  offset : int;
  reason : error_reason;
}

(** Mantiene ordine e ripetizioni delle opzioni. Non interpreta i codici
    applicativi e non applica un catalogo di opzioni. *)
val parse : string -> (message, parse_error) result
