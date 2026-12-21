(** The two unsigned 32-bit components of an NTP timestamp. *)
type timestamp = {
  seconds : int64;
  fraction : int64;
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
  reference_unix : float option;
  originate_unix : float option;
  receive_unix : float option;
  transmit_unix : float option;
  extra_bytes : string;
}

type error =
  | Incomplete_header of { length : int }
  | Non_finite_reference

val error_to_string : error -> string

(** [parse ~reference_unix bytes] decodes the first 48 bytes and preserves
    any trailing bytes. A zero timestamp has no corresponding Unix instant.
    Other timestamps are resolved to the nearest NTP era; ties choose the
    earlier instant. *)
val parse : reference_unix:float -> string -> (packet, error) result
