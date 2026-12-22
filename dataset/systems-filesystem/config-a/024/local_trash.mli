(** Cestino locale per file regolari, senza accessi concorrenti.
    I percorsi relativi sono risolti rispetto alla directory corrente.
    File sorgenti, cestino e destinazioni devono essere sullo stesso filesystem.
    Il catalogo contiene anche il contatore persistente degli identificatori.

    Le operazioni gestiscono gli errori ordinari con rollback dello spostamento.
    Non viene garantita l'atomicità fra catalogo e file in caso di arresto del
    processo o della macchina durante un'operazione. Non modificare manualmente
    il contenuto del cestino mentre il modulo è in uso. *)

type t

type entry = {
  id : int;
  original_path : string;
  name : string;
  removed_at : float; (** Secondi Unix, UTC. *)
}

type error =
  | Not_found of int
  | Conflict of string
  | Not_regular_file of string
  | Invalid_path of string
  | Invalid_catalog of string
  | Id_exhausted
  | Io_error of string

val open_trash : string -> (t, error) result
(** Crea il cestino se necessario, oppure carica e verifica il catalogo. *)

val remove : t -> string -> (int, error) result
(** Sposta un file regolare e restituisce il suo identificatore.
    Non accetta collegamenti simbolici o file interni al cestino.
    Gli identificatori riservati non vengono riutilizzati, anche se lo
    spostamento successivo fallisce. *)

val list : t -> entry list
(** Voci ordinate per identificatore crescente. *)

val restore : t -> ?destination:string -> int -> (string, error) result
(** Ripristina il file, creando le directory parent mancanti.
    Restituisce il percorso assoluto effettivo. Una destinazione esistente,
    incluso un collegamento simbolico interrotto, produce [Conflict]. *)

val purge : t -> int -> (unit, error) result
(** Elimina definitivamente un file e la sua voce di catalogo. *)
