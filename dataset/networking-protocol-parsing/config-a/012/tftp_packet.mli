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

type error = { offset : int; description : string }

(** [parse datagram] parses exactly one TFTP datagram. Offsets are zero-based;
    a missing byte is reported at the end of the datagram. *)
val parse : string -> (packet, error) result
