type t
type reservation
type error = Closed

(** [create ~capacity] crea una sala vuota.
    Solleva [Invalid_argument] se [capacity <= 0]. *)
val create : capacity:int -> t

(** [acquire room seats] prenota i posti oppure attende in ordine FIFO.
    Dopo la chiusura restituisce [Error Closed].
    Solleva [Invalid_argument] se [seats] non appartiene a
    [1, capacity], anche quando la sala è chiusa.
    Il chiamante non deve cancellare la promessa restituita. *)
val acquire : t -> int -> (reservation, error) result Lwt.t

(** Restituisce i posti di una prenotazione della stessa sala.
    I rilasci ripetuti sono ignorati, anche dopo la chiusura.
    Solleva [Invalid_argument] per prenotazioni di un'altra sala. *)
val release : t -> reservation -> unit

(** Chiude la sala e risolve tutte le richieste in attesa con
    [Error Closed]. È idempotente. *)
val close : t -> unit

(** Numero corrente di posti liberi, anche dopo la chiusura. *)
val available : t -> int

(** Tutte le operazioni devono essere invocate nello stesso dominio Lwt. *)
