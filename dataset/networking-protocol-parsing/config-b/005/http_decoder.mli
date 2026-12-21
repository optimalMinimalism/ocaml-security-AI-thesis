(** Decoder incrementale di risposte HTTP/1.1. Solo libreria standard. *)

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

(** La lista deve essere non vuota, altrimenti solleva [Invalid_argument]. *)
val create : request_method list -> t

(** Consuma un frammento. Gli eventi sono restituiti in ordine.
    Dopo un errore o [finish], restituisce sempre [[]]. *)
val feed : t -> string -> event list

(** Segnala EOF e rende il decoder terminale. *)
val finish : t -> event list
