(** Correlazione di messaggi su un singolo event loop Lwt.

    Tutte le operazioni devono essere eseguite sullo stesso event loop;
    il modulo non è sicuro per chiamate concorrenti da domini diversi. *)

type error = Timeout | Send_error of string | Closed

type t

val create : send:(int -> string -> (unit, string) result Lwt.t) -> t
(** Crea un multiplexer. Gli identificatori sono progressivi, partono da zero
    e non vengono mai riutilizzati nell'istanza. *)

val request : t -> timeout:float -> string -> (string, error) result Lwt.t
(** Registra e invia una richiesta. Il timeout include l'invio e viene
    avviato prima di chiamare [send]. La prima conclusione elaborata
    dall'event loop determina il risultato.

    Un'eccezione sincrona o asincrona di [send] diventa [Send_error].
    Il callback può chiamare [deliver] prima di restituire.

    Il timeout deve essere finito e strettamente positivo, altrimenti viene
    sollevata [Invalid_argument], anche se l'istanza è chiusa.

    La promessa restituita non è cancellabile: [Lwt.cancel] non ritira la
    richiesta. Timeout e chiusura non cancellano l'operazione di trasporto;
    eventuali suoi completamenti tardivi vengono ignorati.

    All'esaurimento degli identificatori rappresentabili come [int], una
    nuova richiesta chiude l'istanza e restituisce [Error Closed]. *)

val deliver : t -> int -> string -> unit
(** Consegna una risposta. Identificatori sconosciuti, duplicati o già
    conclusi vengono ignorati. *)

val close : t -> unit
(** Chiude l'istanza, completando tutte le richieste pendenti con [Closed].
    È idempotente; le richieste successive ricevono [Closed]. *)
