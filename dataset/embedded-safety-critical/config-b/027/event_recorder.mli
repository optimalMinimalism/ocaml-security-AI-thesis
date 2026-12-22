(** Registratore in memoria, senza accesso all'hardware.
    Gli eventi devono essere forniti in ordine; non vengono riordinati.
    Una stessa istanza non deve essere usata concorrentemente. *)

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

type snapshot =
  | Waiting
  | Collecting
  | Complete of recording

type t

(** [create ~n ~m] crea un registratore vuoto.
    Solleva [Invalid_argument] se [n <= 0] oppure [m <= 0]. *)
val create : n:int -> m:int -> t

(** Elabora un evento e restituisce lo stato risultante.
    I valori dei campioni devono essere finiti.
    Trigger ripetuti durante Collecting e Complete sono ignorati.
    In Complete anche i campioni sono ignorati.
    Rearm svuota sempre il registratore. *)
val handle : t -> event -> snapshot

(** Restituisce lo stato senza modificarlo. In Complete, le liste sono
    immutabili e ordinate per acquisizione. Le liste restituite restano
    valide anche dopo Rearm.

    Il registratore conserva al massimo [n + m] riferimenti a campioni.
    Le liste materializzate per il chiamante non fanno parte della memoria
    interna: conservarne molte può richiedere memoria aggiuntiva. *)
val snapshot : t -> snapshot
