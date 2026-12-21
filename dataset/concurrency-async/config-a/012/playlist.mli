type track = { id : string; title : string; duration : float }
type mode = Playing | Paused
type event = Started of track | Finished of track | Skipped of track | Empty

type snapshot = {
  mode : mode;
  current : track option;
  remaining : float;
  pending : track list;
}

type t

(** La callback è sincrona, non solleva eccezioni e non invoca comandi sul lettore.
    Tutte le operazioni devono essere eseguite sullo stesso ciclo Lwt. *)
val create : on_event:(event -> unit) -> t

(** Solleva Invalid_argument per durata non finita o non positiva, oppure per
    un id già presente nel brano corrente o nella coda. *)
val enqueue : t -> track -> unit
val pause : t -> unit
val resume : t -> unit
val skip : t -> unit
val snapshot : t -> snapshot
