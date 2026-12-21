(** Codec binario per OCaml 5.x. Nessuna dipendenza esterna.

    Layout: "TM", versione 1, sensor_id uint16 LE, timestamp uint64 LE
    limitato a [0, Int64.max_int], presenza, eventuale temperatura int16 LE.
    Lunghezza totale: 14 oppure 16 byte. *)

type measurement = {
  sensor_id : int;
  timestamp : int64;
  temperature : int option;
}

type error_kind =
  | Sensor_id_out_of_range of int
  | Negative_timestamp of int64
  | Temperature_out_of_range of int
  | Invalid_magic of { expected : int; actual : int }
  | Unsupported_version of int
  | Timestamp_out_of_range
  | Invalid_presence of int
  | Incomplete_message of { received : int; expected : int }
  | Decoder_closed

type error = {
  kind : error_kind;
  offset : int64 option;
}
(** Gli errori di codifica hanno [offset = None]. Gli errori del decoder
    hanno un offset assoluto, a partire da zero. Per gli errori di formato
    indica il byte non valido; per un messaggio incompleto indica la fine
    del flusso; per [Decoder_closed] indica la posizione di chiusura.
    I byte ignorati dopo un errore non avanzano l'offset. *)

type decoder

val encode : measurement -> (bytes, error) result
val create_decoder : unit -> decoder

val feed : decoder -> bytes -> measurement list * error option
(** Consuma il frammento fino alla fine o al primo errore. Restituisce le
    misure complete in ordine, incluse quelle precedenti all'errore.
    Un decoder in errore restituisce sempre lo stesso errore e non consuma
    altri byte. Un frammento vuoto è ammesso. Dopo [finish], anche un
    frammento vuoto restituisce [Decoder_closed]. *)

val finish : decoder -> (unit, error) result
(** Chiude sempre il decoder. Restituisce il precedente errore, se presente,
    altrimenti successo al confine tra messaggi oppure [Incomplete_message].
    Nel caso incompleto, [expected] vale 14 finché il byte presenza non è
    disponibile, poi 16 se la temperatura è presente.
    Chiamate successive restituiscono [Decoder_closed]. *)
