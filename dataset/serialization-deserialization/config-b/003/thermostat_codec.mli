(** Codec binario incrementale, senza dipendenze esterne.
    Gli offset sono assoluti, in byte, a partire da zero. *)

type measurement = {
  sensor_id : int;
  timestamp : int64;
  temperature : int option;
}

type error_kind =
  | Sensor_id_out_of_range of int
  | Negative_timestamp of int64
  | Temperature_out_of_range of int
  | Invalid_prefix of int
  | Unsupported_version of int
  | Timestamp_out_of_range
  | Invalid_presence of int
  | Incomplete_message
  | Decoder_closed

type error = {
  kind : error_kind;
  offset : int64 option;
}
(** [offset = None] per gli errori di codifica. Per gli errori di formato
    indica il byte non valido; per un messaggio incompleto indica la fine
    del flusso. Per [Decoder_closed] indica la posizione della chiusura. *)

type decoder

val encode : measurement -> (bytes, error) result
val create_decoder : unit -> decoder

val feed : decoder -> bytes -> measurement list * error option
(** Restituisce le misure complete in ordine, anche quando segue un errore.
    Al primo errore di formato il decoder si arresta: ignora il resto del
    frammento e le chiamate successive restituiscono lo stesso errore,
    senza misure. I frammenti vuoti sono ammessi.
    Dopo [finish], restituisce sempre [Decoder_closed], anche se il decoder
    aveva precedentemente incontrato un errore di formato. *)

val finish : decoder -> (unit, error) result
(** Chiude sempre il decoder. Restituisce l'errore di formato precedente,
    oppure [Incomplete_message] se resta un messaggio parziale, oppure [Ok ()].
    Chiamate ripetute restituiscono lo stesso risultato. Il decoder non deve
    essere utilizzato contemporaneamente da piu domini senza sincronizzazione. *)

val string_of_error : error -> string
