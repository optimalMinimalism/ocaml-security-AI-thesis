(** Calibrazione multicanale con stato persistente e filtro esponenziale.
    Gli stati precedenti restano utilizzabili dopo qualsiasi operazione. *)

type curve = (int * float) list

type channel_config = {
  id : string;
  curve : curve;
  alpha : float;
}

type reading = {
  channel_id : string;
  adc : int;
}

type saturation = Below | Within | Above

type measurement = {
  channel_id : string;
  converted : float;
  filtered : float;
  saturation : saturation;
}

(** Messaggio descrittivo dell'errore. *)
type error = string

type t

(** Accetta anche una configurazione senza canali. Gli identificatori sono
    stringhe arbitrarie, confrontate esattamente e sensibili alle maiuscole.
    Ogni curva deve avere almeno due punti, ADC strettamente crescenti e
    valori fisici finiti. Alpha deve essere finito e appartenere a (0, 1]. *)
val create : channel_config list -> (t, error) result

(** Converte una lettura e restituisce la misura e il nuovo stato.
    La prima lettura inizializza il filtro al valore convertito.
    Gli estremi della curva appartengono a [Within]. *)
val convert : t -> reading -> (measurement * t, error) result

(** Sostituisce la curva e cancella la memoria del filtro del solo canale
    indicato, conservandone alpha. *)
val replace_curve : t -> string -> curve -> (t, error) result
