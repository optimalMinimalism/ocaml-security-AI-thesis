type t = {
  stop : unit -> unit Lwt.t;
  finished : unit Lwt.t;
}
(** [stop ()] richiede l'arresto e attende il callback in corso e la
    chiusura del file. È idempotente e propaga l'eventuale errore del worker.
    [finished] termina alla conclusione del monitoraggio, anche in caso di
    errore. Cancellare queste promesse non cancella il worker.

    Il callback non deve attendere [stop ()] o [finished] dello stesso
    monitor: creerebbe un'attesa circolare. *)

val start :
  path:string ->
  interval:float ->
  on_line:(string -> unit Lwt.t) ->
  t
(** Inizia a leggere dall'inizio. [interval] deve essere positivo e finito;
    altrimenti viene sollevata immediatamente [Invalid_argument].

    Le righe sono separate da LF; LF viene rimosso, mentre un eventuale CR
    resta nella stringa. Il frammento finale senza LF non viene consegnato.
    I callback sono serializzati. Le loro eccezioni terminano [finished]
    con errore dopo la chiusura delle risorse.

    ENOENT e ENOTDIR durante il controllo/apertura del percorso sono
    considerati assenze temporanee. Gli altri errori terminano il worker.
    Il file aperto deve essere regolare.

    La sostituzione è identificata da dispositivo e inode; il troncamento
    da una dimensione osservata inferiore alla posizione letta. Modifiche
    interamente avvenute tra due controlli possono non essere rilevate.
    Non vengono svuotati i dati residui di un inode sostituito. *)
