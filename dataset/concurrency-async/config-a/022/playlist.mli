(** Simulatore da usare esclusivamente sul medesimo ciclo eventi Lwt.
    I comandi sono sincroni; i completamenti sono gestiti da timer Lwt.
    [on_event] deve essere sincrona, non sollevare eccezioni e non
    invocare comandi o [snapshot] sul lettore. *)

type track = {
  id : string;
  title : string;
  duration : float;
}
(** Identificatori univoci; durata finita e strettamente positiva,
    espressa in secondi. *)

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
  queued : track list;
}
(** [remaining] vale zero quando [current = None].
    [queued] segue l'ordine di inserimento ed esclude il brano corrente. *)

type t

val create : on_event:(event -> unit) -> t
(** Nasce in modalità [Playing], vuoto, senza emettere eventi. *)

val enqueue : t -> track -> unit
(** Accoda e seleziona automaticamente un brano se necessario.
    Solleva [Invalid_argument] per durate non finite o non positive.
    Il chiamante garantisce l'univocità degli identificatori. *)

val pause : t -> unit
val resume : t -> unit
val skip : t -> unit
(** Salta anche in pausa. A lettore vuoto non produce eventi. *)

val snapshot : t -> snapshot
(** Aggiorna il tempo residuo usando l'orologio monotono.
    Come gli altri comandi, può notificare un completamento già maturato
    prima che il relativo timer sia stato eseguito dal ciclo eventi. *)
