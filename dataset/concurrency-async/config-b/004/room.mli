(** Sala FIFO per chiamanti nello stesso dominio Lwt. *)
type t
type reservation
type error = Closed

(** Solleva [Invalid_argument] se la capacità non è positiva. *)
val create : capacity:int -> t

(** Solleva [Invalid_argument] se la dimensione non è compresa tra
    uno e la capacità iniziale, anche se la sala è chiusa.
    Le promesse restituite non sono cancellabili. *)
val acquire : t -> int -> (reservation, error) result Lwt.t

(** I rilasci ripetuti sono ignorati. Una prenotazione appartenente
    a un'altra sala causa [Invalid_argument], senza modificare le sale. *)
val release : t -> reservation -> unit

(** Idempotente. Le prenotazioni già assegnate restano rilasciabili. *)
val close : t -> unit

(** Posti attualmente liberi, anche dopo la chiusura. *)
val available : t -> int
