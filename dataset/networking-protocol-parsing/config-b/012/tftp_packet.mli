(** A TFTP option name and value. Names are normalized to ASCII lowercase;
    values are preserved verbatim. *)
type option_pair = string * string

type request = {
  filename : string;
  mode : string;
  options : option_pair list;
}

type packet =
  | RRQ of request
  | WRQ of request
  | DATA of { block : int; data : string }
  | ACK of { block : int }
  | ERROR of { code : int; message : string }
  | OACK of option_pair list

type error = {
  offset : int;
  description : string;
}

(** [parse datagram] parses exactly one UDP payload. Offsets are zero-based;
    a missing byte is reported at the end of the datagram. DATA payloads are
    arbitrary byte strings and are not subject to a fixed size limit. *)
val parse : string -> (packet, error) result
