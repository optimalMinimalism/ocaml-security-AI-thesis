(** Barriera riutilizzabile per un unico event loop Lwt.
    Non utilizzare da Domain o thread diversi. *)

type outcome = Passed | Timed_out | Closed

type t

val create : n:int -> timeout:float -> t
(** [create ~n ~timeout] crea una barriera con generazione iniziale zero.
    Solleva [Invalid_argument] se [n <= 0] oppure se [timeout] non è
    strettamente positivo e finito. Il timeout è espresso in secondi. *)

val attend : t -> (int * outcome) Lwt.t
(** Registra immediatamente un partecipante nella generazione corrente.
    Il primo arrivo avvia il timeout. Il raggiungimento di [n] arrivi
    completa la generazione con [Passed]; la scadenza la completa con
    [Timed_out], anche se incompleta. Entrambi aprono la generazione
    successiva prima della notifica ai partecipanti.

    La promessa restituita non è cancellabile: la cancellazione non può
    ritirare un partecipante già registrato.

    Dopo [close], restituisce immediatamente [Closed] con il numero della
    generazione alla quale è avvenuta la chiusura. *)

val close : t -> unit
(** Chiude definitivamente la barriera e completa le attese aperte con
    [Closed]. È idempotente. Non modifica generazioni già terminate. *)
