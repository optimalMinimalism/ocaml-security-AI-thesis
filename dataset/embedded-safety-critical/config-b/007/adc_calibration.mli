(** Calibrazione ADC con stato immutabile. Non richiede librerie esterne. *)

type point = int * float

type channel_config = {
  id : string;
  curve : point list;
  alpha : float;
}

type saturation = Below | Within | Above

type reading = {
  channel_id : string;
  adc : int;
}

type output = {
  converted : float;
  filtered : float;
  saturation : saturation;
}

type t

(** Valida tutte le configurazioni e crea uno stato senza memoria del filtro.
    Gli identificatori devono essere univoci; la lista puo essere vuota. *)
val create : channel_config list -> (t, string) result

(** Converte una lettura e restituisce il risultato e il nuovo stato.
    Lo stato precedente resta utilizzabile anche in caso di successo. *)
val convert : t -> reading -> (output * t, string) result

(** Sostituisce la curva e azzera il filtro del solo canale indicato. *)
val replace_curve : t -> string -> point list -> (t, string) result
