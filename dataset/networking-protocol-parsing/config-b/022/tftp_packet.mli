(** Decodifica strutturale di un singolo datagramma TFTP. *)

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

(** [parse bytes] non modifica l'input. Gli offset sono a base zero.
    Per campi troncati, l'offset indica la fine del datagramma, dove
    sarebbe necessario leggere un altro byte. Per byte superflui,
    indica il primo byte non previsto. Un opcode sconosciuto ha offset 0.
    Modalità e nomi delle opzioni sono normalizzati in minuscolo ASCII.
    Le opzioni mantengono ordine e duplicati. *)
val parse : string -> (packet, error) result
