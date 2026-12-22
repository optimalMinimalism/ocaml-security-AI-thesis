(** Decodifica di un singolo datagramma TFTP, senza intestazioni IP/UDP.
    Richiede soltanto la libreria standard di OCaml 5.x. *)

type option_pair = string * string

type request = {
  filename : string;
  mode : string;
  options : option_pair list;
}

type packet =
  | Rrq of request
  | Wrq of request
  | Data of { block : int; data : string }
  | Ack of int
  | Error of { code : int; message : string }
  | Oack of option_pair list

type error = {
  offset : int;
  description : string;
}

(** [parse bytes] interpreta esattamente un datagramma.

    Gli offset sono indici di byte a partire da zero. Per un campo troncato,
    l'offset indica la fine dell'input, cioè il primo byte mancante. Per dati
    aggiuntivi, indica il primo byte inatteso.

    Modalità e nomi delle opzioni vengono convertiti in minuscolo ASCII.
    L'ordine e gli eventuali duplicati delle opzioni vengono conservati.
    Non vengono verificati i valori delle opzioni né la modalità negoziata.

    Nome del file, modalità e nomi delle opzioni devono essere non vuoti.
    I valori delle opzioni e il messaggio ERROR possono essere vuoti.
    OACK deve contenere almeno una coppia di opzioni.
    DATA conserva tutti i byte successivi al numero di blocco, senza limiti
    fissi di dimensione. *)
val parse : string -> (packet, error) result
