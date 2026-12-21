type request_method = Head | Other

type field = string * string

type event =
  | Headers of {
      index : int;
      code : int;
      reason : string;
      fields : field list;
    }
  | Body of { index : int; bytes : string }
  | Trailers of { index : int; fields : field list }
  | End_response of { index : int }
  | Error of { offset : int64; reason : string }

type t

(** La lista deve essere non vuota; altrimenti solleva Invalid_argument.
    Gli indici delle richieste partono da zero. *)
val create : request_method list -> t

(** Consuma un frammento, anche vuoto, ed emette gli eventi disponibili.
    Dopo Error o finish restituisce sempre [].

    Gli offset sono assoluti, in byte, a partire da zero. Gli errori
    relativi a una riga indicano l'inizio della riga; gli errori di
    framing delle intestazioni indicano la riga vuota conclusiva.
    Gli errori su terminatori indicano il byte errato; quelli di fine
    flusso indicano la posizione immediatamente successiva all'input. *)
val feed : t -> string -> event list

(** Segnala definitivamente la fine del flusso. *)
val finish : t -> event list
