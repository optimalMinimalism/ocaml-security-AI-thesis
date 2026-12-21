(** Distributore in memoria. Tutte le operazioni devono essere eseguite
    nello stesso ciclo eventi Lwt, senza accessi concorrenti da altri domini
    o thread. Le operazioni sincrone non cedono il controllo al ciclo eventi. *)

type t
type subscription
type error = Closed

val create : unit -> t

val subscribe :
  t -> topic:string -> capacity:int -> (subscription, error) result
(** Capacità strettamente positiva, altrimenti [Invalid_argument].
    Su un distributore chiuso restituisce sempre [Error Closed]. *)

val publish : t -> topic:string -> string -> int
(** Consegna a ogni sottoscrizione aperta dell'argomento, scartando il
    messaggio più vecchio se necessario. Restituisce il numero di consegne.
    Gli argomenti sono confrontati esattamente, distinguendo maiuscole e
    minuscole. Non conserva messaggi in assenza di sottoscrittori. *)

val next : subscription -> string option Lwt.t
(** Restituisce il prossimo messaggio o attende. Su una sottoscrizione
    chiusa restituisce [None]. Una seconda lettura mentre ne esiste già
    una pendente solleva [Invalid_argument]. Cancellare una lettura pendente
    rimuove soltanto quella lettura, senza chiudere la sottoscrizione. *)

val unsubscribe : subscription -> unit
(** Idempotente. Scarta la coda e risolve con [None] la lettura pendente. *)

val close : t -> unit
(** Idempotente. Chiude tutte le sottoscrizioni e impedisce nuove consegne
    e sottoscrizioni. *)
