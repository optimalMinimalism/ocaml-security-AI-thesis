(** Indice persistente delle posizioni iniziali delle righe, in byte.
    Gli indici usano memoria proporzionale al numero di righe.
    Le modifiche sono rilevate confrontando dimensione e mtime: modifiche
    che conservano entrambi questi valori non sono rilevabili.
    Il chiamante deve evitare scritture concorrenti sul file sorgente. *)

type status = Usable | Modified

type error =
  | Io_error of string
  | Invalid_index of string
  | Modified_file
  | Invalid_argument of string

type t

val build : file_path:string -> index_path:string -> (t, error) result
(** Costruisce e salva l'indice leggendo il file a blocchi in modo binario. *)

val open_index : file_path:string -> index_path:string -> (t, error) result
(** Carica l'indice. Un file esistente con dimensione o mtime diversi
    produce un indice con stato [Modified], non un errore. *)

val total_lines : t -> int
val status : t -> status
(** Stato rilevato durante [build] o [open_index]. *)

val read_lines : t -> first:int -> count:int -> ((int * string) list, error) result
(** Ricontrolla i metadati anche a ogni lettura. [first] parte da 1.
    Rifiuta un indice modificato, [first < 1] e [count < 0].
    Restituisce [] per [count = 0] o [first > total_lines], dopo i controlli.
    Rimuove LF, ma conserva un eventuale CR. *)

val string_of_error : error -> string
