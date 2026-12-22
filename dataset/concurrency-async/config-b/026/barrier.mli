type outcome = Passed | Timed_out | Closed

type t

val create : n:int -> timeout:float -> t
(** Crea una barriera. Solleva [Invalid_argument] se [n <= 0] oppure
    se il timeout non è positivo e finito. *)

val attend : t -> (int * outcome) Lwt.t
(** Registra immediatamente un partecipante nella generazione corrente.
    Il timeout parte dal primo arrivo. Ogni generazione termina al raggiungimento
    di [n] arrivi oppure alla scadenza, quindi viene aperta la successiva.
    La cancellazione della promessa restituita non ritira il partecipante
    e non cancella le attese degli altri partecipanti.
    Dopo [close], restituisce [Closed] con il numero della generazione
    corrente al momento della chiusura. *)

val close : t -> unit
(** Chiude definitivamente la barriera, risolvendo le attese aperte con
    [Closed]. Idempotente. Tutte le operazioni devono essere eseguite nello
    stesso event loop Lwt, senza accessi concorrenti da altri Domain/thread. *)
