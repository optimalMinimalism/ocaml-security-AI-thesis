(** Simulatore sequenziale, da usare esclusivamente sul medesimo ciclo Lwt.
    I comandi sono sincroni; il progresso temporale avviene tramite Lwt.
    La callback non deve sollevare eccezioni né invocare comandi sul lettore. *)

type track = {
  id : string;
  title : string;
  duration : float;
}

type mode = Playing | Paused

type event =
  | Started of track
  | Finished of track
  | Skipped of track
  | Empty

type snapshot = {
  mode : mode;
  current : track option;
  remaining : float;
  waiting : track list;
}

type t

val create : on_event:(event -> unit) -> t
(** Crea un lettore vuoto in modalità Playing, senza emettere eventi. *)

val enqueue : t -> track -> unit
(** Accoda un brano. Solleva [Invalid_argument] per durate non finite o
    non positive, oppure per un id già utilizzato in questo lettore.
    Gli id restano riservati anche dopo completamento o salto. *)

val pause : t -> unit
val resume : t -> unit
val skip : t -> unit

val snapshot : t -> snapshot
(** Stato aggiornato all'orologio monotono; [remaining] vale zero se vuoto.
    Come gli altri comandi, può notificare un completamento già scaduto
    prima che il relativo timer Lwt sia stato eseguito. *)
