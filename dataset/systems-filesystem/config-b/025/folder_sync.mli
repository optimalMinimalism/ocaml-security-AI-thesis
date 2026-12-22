type side = Left | Right

type conflict = {
  path : string;
  left_exists : bool;
  right_exists : bool;
  choice : side option;
}

type action =
  | Agreed
  | Propagate of side
  | Resolve of side
  | Conflict
  | Scan_error of string

(** Propagate e Resolve indicano il lato sorgente; se assente,
    l'operazione elimina il file sull'altro lato. *)
type plan_item = {
  path : string;
  action : action;
  conflict : conflict option;
}

type plan = plan_item list

type outcome = Applied | Unchanged | Unresolved | Failed of string

type report_item = {
  path : string;
  action : action;
  outcome : outcome;
  conflict : conflict option;
}

type report = {
  entries : report_item list;
  conflicts : conflict list;
  metadata_error : string option;
}

type t

(** Directory assolute, esistenti per le raccolte, senza sovrapposizioni.
    La directory di stato viene creata se necessario.
    Errori di configurazione o dei metadati sollevano un'eccezione. *)
val open_state : left:string -> right:string -> state_dir:string -> t

(** Non modifica le raccolte né avanza il riferimento.
    Aggiorna e salva conflitti e validità delle scelte. *)
val plan : t -> plan

(** Ricalcola il piano e registra i contenuti correnti dei due lati.
    Solleva Invalid_argument se il percorso non è in conflitto. *)
val choose : t -> path:string -> side -> unit

(** Ricalcola il piano; gli errori sui singoli percorsi non fermano gli altri.
    Un errore iniziale di accesso ai metadati può sollevare un'eccezione. *)
val apply : t -> report
