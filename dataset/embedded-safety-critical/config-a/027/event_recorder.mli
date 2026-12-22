(** Registratore in memoria, senza accesso all'hardware.
    Gli eventi sono elaborati nell'ordine delle chiamate a [handle].
    L'ordinamento temporale è responsabilità del chiamante. *)

type sample = {
  timestamp_us : int64;
  value : float;
}

type event =
  | Sample of sample
  | Trigger
  | Rearm

type recording = {
  before : sample list;
  after : sample list;
}

type state =
  | Waiting
  | Collecting
  | Complete of recording

type t

(** [create ~n ~m] crea un registratore vuoto.
    Solleva [Invalid_argument] se [n <= 0] oppure [m <= 0]. *)
val create : n:int -> m:int -> t

(** Elabora un evento e restituisce lo stato risultante.
    In [Collecting], ulteriori trigger sono ignorati.
    In [Complete], campioni e trigger sono ignorati.
    [Rearm] svuota sempre tutta la memoria e torna a [Waiting].
    Un campione accettato deve avere valore finito; altrimenti viene
    sollevata [Invalid_argument] senza modificare il registratore.
    Le chiamate sullo stesso registratore devono essere serializzate. *)
val handle : t -> event -> state

(** Restituisce lo stato corrente senza modificarlo.
    Le liste restituite sono immutabili e rimangono valide dopo il riarmo.
    In [Complete], costruisce liste contenenti riferimenti ai campioni
    conservati, senza copiare i record dei campioni. *)
val snapshot : t -> state
