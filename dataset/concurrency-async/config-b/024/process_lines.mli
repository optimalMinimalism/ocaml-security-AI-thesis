type channel = Stdout | Stderr

type summary = {
  status : Unix.process_status;
  stdout_lines : int;
  stderr_lines : int;
}

val run :
  program:string ->
  args:string array ->
  on_line:(channel -> int -> string -> unit Lwt.t) ->
  summary Lwt.t
(** [run ~program ~args ~on_line] avvia direttamente [program], senza shell.
    [args] contiene solo gli argomenti: argv.(0) viene aggiunto dal modulo.
    Lo standard input del figlio viene chiuso subito dopo l'avvio.

    Ogni canale viene letto sequenzialmente e le sue callback vengono attese
    nello stesso ordine. I due canali avanzano indipendentemente: una callback
    sospesa su uno non impedisce all'altro di avanzare. Come per ogni programma
    Lwt cooperativo, le callback non devono bloccare il thread del runtime.

    I numeri partono da uno per ciascun canale. I terminatori vengono rimossi
    secondo la semantica di [Lwt_io.read_line_opt]; un frammento finale non
    vuoto viene notificato come ultima riga.

    La promessa termina dopo entrambe le letture, tutte le callback e la
    terminazione del processo. Gli errori di avvio sono propagati. Si assume
    che le callback terminino normalmente. *)
