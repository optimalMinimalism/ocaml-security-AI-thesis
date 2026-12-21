(** Correlazione di richieste su un singolo event loop Lwt.
    Tutte le operazioni devono essere eseguite sullo stesso event loop. *)

type t

type error = Timeout | Send_error of string | Closed

(** [create ~send] crea un'istanza. [send id payload] può anche chiamare
    [deliver] in modo sincrono prima di restituire la propria promessa. *)
val create : send:(int -> string -> (unit, string) result Lwt.t) -> t

(** [request t ~timeout payload] avvia una richiesta. [timeout] deve essere
    finito e strettamente positivo, altrimenti viene sollevata
    [Invalid_argument]. Il timeout include il tempo di invio.

    La cancellazione della promessa restituita rimuove la richiesta pendente.
    Gli identificatori non vengono riutilizzati; se lo spazio degli interi è
    esaurito, viene sollevata [Failure]. *)
val request : t -> timeout:float -> string -> (string, error) result Lwt.t

(** Consegna una risposta; le risposte non pendenti sono ignorate. *)
val deliver : t -> int -> string -> unit

(** Chiude l'istanza. L'operazione è idempotente. *)
val close : t -> unit
