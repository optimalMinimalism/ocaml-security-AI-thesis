(** NTP header decoding. Only the OCaml standard library is required. *)

type timestamp = {
  seconds : int64;
  fraction : int64;
  unix : float option;
}

type packet = {
  leap : int;
  version : int;
  mode : int;
  stratum : int;
  poll : int;
  precision : int;
  root_delay : float;
  root_dispersion : float;
  reference_identifier : string;
  reference_timestamp : timestamp;
  origin_timestamp : timestamp;
  receive_timestamp : timestamp;
  transmit_timestamp : timestamp;
  extra : string;
}

type error =
  | Incomplete_header of { length : int }
  | Non_finite_reference

(** Decode a datagram. An all-zero timestamp has [unix = None].
    Era selection chooses the earlier instant in case of a tie. *)
val parse : reference_unix:float -> string -> (packet, error) result

val string_of_error : error -> string
