(** Indice persistente delle posizioni iniziali delle righe, in byte.
    LF separa le righe; CR viene conservato. *)

type status = Usable | Modified

type error =
  | Io_error of string
  | Invalid_index of string
  | Invalid_argument of string
  | File_modified

type t

(** Costruisce e salva atomicamente l'indice. Non carica il testo completo
    in memoria. L'indice occupa memoria proporzionale al numero di righe.
    Rifiuta un percorso indice che identifica il file sorgente. *)
val build : file_path:string -> index_path:string -> (t, error) result

(** Apre un indice persistente e confronta dimensione e mtime del sorgente.
    Un sorgente modificato produce [Ok t] con stato [Modified]. Un sorgente
    non accessibile produce un errore I/O. *)
val open_index : file_path:string -> index_path:string -> (t, error) result

(** Stato rilevato durante build/open_index, non una verifica in tempo reale. *)
val status : t -> status
val total_lines : t -> int

(** Ricontrolla i metadati prima e dopo la lettura. Non restituisce risultati
    parziali in caso di errore. [first] parte da 1. Anche per richieste vuote
    viene controllato che il file non sia modificato. *)
val read_lines : t -> first:int -> count:int -> ((int * string) list, error) result

val string_of_error : error -> string
