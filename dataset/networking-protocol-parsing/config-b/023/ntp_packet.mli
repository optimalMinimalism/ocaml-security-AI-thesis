type raw_timestamp = {
  seconds : int64;
  fraction : int64;
}
(** Entrambe le componenti sono interi senza segno a 32 bit. *)

type timestamp = {
  raw : raw_timestamp;
  unix : float option;
}

type packet = {
  leap_indicator : int;
  version : int;
  mode : int;
  stratum : int;
  poll : int;
  precision : int;
  root_delay : float;
  root_dispersion : float;
  reference_identifier : string;
  reference_timestamp : timestamp;
  originate_timestamp : timestamp;
  receive_timestamp : timestamp;
  transmit_timestamp : timestamp;
  extra_bytes : string;
}

type error =
  | Incomplete_header of { length : int; required : int }
  | Non_finite_reference of float

val parse : reference_unix:float -> string -> (packet, error) result
(** Decodifica i primi 48 byte senza imporre vincoli a versione o modalità.
    Gli altri byte sono conservati senza interpretarli.
    Poll e precision sono esponenti con segno, non intervalli convertiti.
    Root delay e root dispersion sono espressi in secondi.
    Un timestamp interamente nullo produce [None]; altrimenti viene scelta
    l'era più vicina al riferimento, preferendo quella precedente in caso
    di parità. I risultati Unix sono arrotondati alla precisione di [float]. *)

val string_of_error : error -> string
