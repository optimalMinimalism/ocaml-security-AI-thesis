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

(** Tutte le operazioni devono essere eseguite nello stesso event loop Lwt.
    [max_batch] deve essere positivo; [max_wait] deve essere positivo e finito.
    Parametri non validi causano [Invalid_argument].
    Il callback non deve attendere operazioni sullo stesso writer: tali attese
    potrebbero dipendere dal completamento del callback stesso. *)
val create :
  max_batch:int ->
  max_wait:float ->
  write:(measurement list -> (unit, string) result Lwt.t) ->
  t

(** Accetta immediatamente una misurazione, salvo che il writer sia chiuso.
    La promessa restituita comunica l'esito del lotto che la contiene.
    Cancellare la promessa non annulla la misurazione accettata. *)
val append : t -> measurement -> (unit, error) result Lwt.t

(** Sigilla il lotto corrente e attende tutti gli elementi accettati prima
    della chiamata. Gli errori sono comunicati solo dalle promesse [append].
    La cancellazione dell'attesa non interrompe le scritture. *)
val flush : t -> unit Lwt.t

(** Rifiuta immediatamente nuovi elementi e attende lo svuotamento finale.
    Idempotente; gli errori restano sulle promesse [append]. *)
val close : t -> unit Lwt.t
