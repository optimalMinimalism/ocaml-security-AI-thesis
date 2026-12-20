(** Calibrazione multicanale con stato persistente e filtro esponenziale. *)

type point = int * float
type curve = point list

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

type output = {
  converted : float;
  filtered : float;
  saturation : saturation;
}

type error =
  | Unknown_channel of string
  | Duplicate_channel of string
  | Invalid_alpha of string * float
  | Too_few_points of string
  | Non_finite_value of string * int
  | Non_increasing_adc of string * int * int

val string_of_error : error -> string

type t
(** Stato astratto immutabile. Gli stati precedenti restano utilizzabili. *)

val create : channel_config list -> (t, error) result
(** Accetta anche una lista vuota. Gli identificatori sono stringhe arbitrarie,
    confrontate esattamente e con distinzione fra maiuscole e minuscole.
    Ogni curva deve avere almeno due punti, ADC strettamente crescenti e
    valori fisici finiti. Alpha deve essere finito e appartenere a (0, 1]. *)

val convert : t -> reading -> (output * t, error) result
(** Interpola o satura, quindi aggiorna solo il filtro del canale letto.
    La prima lettura inizializza il filtro al valore convertito.
    Gli estremi della curva appartengono a [Within]. *)

val replace_curve : t -> string -> curve -> (t, error) result
(** Sostituisce una curva valida, preservando alpha e azzerando soltanto
    la memoria del filtro interessato. In caso di errore non cambia nulla. *)
