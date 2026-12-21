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
(** [args] contiene soltanto gli argomenti, senza il nome del programma.
    [program] viene eseguito direttamente, senza shell.
    Le callback sono sequenziali per ciascun canale e concorrenti fra canali.
    Il risultato diventa disponibile dopo EOF, callback e attesa del processo.
    Le eccezioni segnalate durante l'avvio vengono propagate. *)
