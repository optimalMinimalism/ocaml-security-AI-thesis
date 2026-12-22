(** Correlazione di messaggi su un unico event loop Lwt.

    Tutte le operazioni devono essere eseguite sullo stesso event loop,
    senza accessi concorrenti da altri domini o thread. *)

type error = Timeout | Send_error of string | Closed

type t

val create : send:(int -> string -> (unit, string) result Lwt.t) -> t
(** Il callback può chiamare [deliver] sincronicamente. Le sue eccezioni
    vengono convertite in [Send_error (Printexc.to_string exn)]. *)

val request : t -> timeout:float -> string -> (string, error) result Lwt.t
(** Registra e avvia immediatamente una richiesta. Il timeout include
    l'invio; la prima conclusione elaborata determina l'esito.

    Gli identificatori partono da zero, crescono e non vengono riutilizzati.
    Solleva [Invalid_argument] per timeout non finiti o non strettamente
    positivi, oppure se lo spazio degli identificatori [int] è esaurito.
    La validazione del timeout avviene anche su un componente chiuso.

    Cancellare la promessa restituita non cancella la richiesta interna:
    questa resta pendente fino a risposta, errore, timeout o chiusura. *)

val deliver : t -> int -> string -> unit
(** Completa la richiesta identificata, se ancora pendente.
    Risposte duplicate, sconosciute o tardive vengono ignorate. *)

val close : t -> unit
(** Chiusura idempotente: completa tutte le richieste pendenti con [Closed].
    Le richieste successive restituiscono [Error Closed] senza inviare.
    Gli invii già avviati possono terminare successivamente; i loro esiti
    vengono ignorati. Il trasporto rimane di responsabilità del chiamante. *)
