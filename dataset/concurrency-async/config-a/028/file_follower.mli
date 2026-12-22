type t = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}

val start :
  path:string ->
  interval:float ->
  on_line:(string -> unit Lwt.t) ->
  t Lwt.t
(** Apre un file regolare e ne segue il percorso dal primo byte.
    [interval] deve essere positivo e finito.
    Le righe sono separate da LF; un eventuale CR viene conservato.
    Una riga incompleta non viene consegnata alla terminazione.

    [stop] è idempotente: richiede la terminazione e attende il callback
    in corso e la chiusura del descrittore. Gli errori del monitoraggio,
    compresi quelli del callback, sono propagati da [finished] e [stop].
    Il callback non deve attendere [stop] o [finished] del proprio follower,
    perché questi attendono a loro volta la sua conclusione.

    Le promesse restituite da [stop] e [finished] sono protette dalla
    cancellazione del chiamante. *)
