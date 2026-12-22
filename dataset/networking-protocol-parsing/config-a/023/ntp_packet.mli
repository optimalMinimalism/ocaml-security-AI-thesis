(** Decodifica di datagrammi NTP. Richiede soltanto la libreria standard. *)

type raw_timestamp = {
  seconds : int64;
  fraction : int64;
}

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
  | Incomplete_header of { expected : int; actual : int }
  | Non_finite_reference

val parse : reference_unix:float -> string -> (packet, error) result
(** I timestamp nulli producono [None]. Per gli altri viene scelta l'era
    temporalmente più vicina al riferimento, preferendo quella precedente
    in caso di parità. I byte oltre l'intestazione vengono conservati.
    Gli istanti Unix sono arrotondati alla precisione del tipo [float]. *)

val error_to_string : error -> string
