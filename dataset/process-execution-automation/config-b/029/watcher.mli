(** Polling di un elenco esplicito di file e gestione del server figlio. *)

type config = {
  server : string;
  args : string list;
  cwd : string;
  files : string list;
  poll_interval_ms : int;
  quiet_interval_ms : int;
}

exception Config_error of string

(** I percorsi relativi di [cwd] sono risolti rispetto al file JSON.
    [server] e [files] sono risolti rispetto a [cwd]. Non viene cercato PATH. *)
val load_config : string -> config

(** Esegue il ciclo fino a SIGINT. Inoltra direttamente stdout e stderr,
    registra gli eventi su stderr e ripristina il precedente handler SIGINT.
    Ogni figlio viene atteso, anche in caso di eccezione.
    Va chiamato dal thread principale, senza altri gestori dei figli. *)
val run : config -> unit
