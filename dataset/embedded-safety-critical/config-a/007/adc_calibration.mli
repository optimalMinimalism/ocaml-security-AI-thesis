(** Calibrazione e filtraggio di letture ADC. Lo stato è immutabile:
    un'operazione fallita non modifica lo stato passato dal chiamante. *)

type curve = (int * float) list

type channel_config = {
  id : string;
  curve : curve;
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

(** Valida tutte le configurazioni e crea lo stato iniziale. *)
val create : channel_config list -> (t, string) result

(** Converte una lettura e restituisce il risultato e il nuovo stato. *)
val convert : t -> reading -> (output * t, string) result

(** Sostituisce la curva e azzera il filtro del solo canale indicato. *)
val replace_curve : t -> string -> curve -> (t, string) result
