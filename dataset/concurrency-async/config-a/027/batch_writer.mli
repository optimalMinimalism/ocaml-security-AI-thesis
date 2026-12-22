type measurement = {
  sensor : string;
  value : float;
  timestamp : float;
}

type error =
  | Closed
  | Write_error of string
  | Write_exception of exn

type t

val create :
  max_batch:int ->
  max_wait:float ->
  write:(measurement list -> (unit, string) result Lwt.t) ->
  t
(** Solleva [Invalid_argument] se [max_batch <= 0] oppure se
    [max_wait] non è finito e strettamente positivo. *)

val append : t -> measurement -> (unit, error) result Lwt.t
(** Accetta immediatamente la misurazione, salvo chiusura, e attende
    l'esito del lotto che la contiene. La cancellazione della promessa
    restituita non annulla la misurazione accettata. *)

val flush : t -> unit Lwt.t
(** Sigilla il lotto corrente e attende il completamento delle scritture
    di tutti gli elementi accettati prima della chiamata. Gli errori
    sono riportati soltanto dalle promesse [append]. *)

val close : t -> unit Lwt.t
(** Rifiuta immediatamente nuovi elementi e attende lo svuotamento finale.
    È idempotente. La cancellazione di una promessa restituita da [flush]
    o [close] non interrompe le scritture. *)
