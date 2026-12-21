(** Distributore in memoria per un singolo ciclo eventi Lwt.
    Le operazioni devono essere chiamate dallo stesso dominio OCaml.
    Non conserva messaggi per sottoscrizioni future. *)

type t
type subscription
type error = Closed

val create : unit -> t

(** [subscribe bus ~topic ~capacity] crea una coda indipendente.
    Dopo la chiusura restituisce [Error Closed].
    Su un bus aperto, una capacità non positiva solleva [Invalid_argument]. *)
val subscribe :
  t -> topic:string -> capacity:int -> (subscription, error) result

(** Consegna a tutte le sottoscrizioni aperte dell'argomento e ne restituisce
    il numero. Se una coda è piena, elimina il messaggio più vecchio.
    Dopo la chiusura restituisce zero. *)
val publish : t -> topic:string -> string -> int

(** Restituisce il prossimo messaggio, attendendo se necessario.
    Restituisce [None] se la sottoscrizione è chiusa.
    È consentita al massimo una lettura pendente per sottoscrizione;
    una seconda lettura pendente solleva [Invalid_argument].
    Annullare la promessa rimuove la lettura pendente senza chiudere
    la sottoscrizione. *)
val next : subscription -> string option Lwt.t

(** Chiude la sottoscrizione, scarta la coda e termina con [None]
    la lettura pendente. Idempotente. *)
val unsubscribe : subscription -> unit

(** Chiude il distributore e tutte le sue sottoscrizioni. Idempotente. *)
val close : t -> unit
