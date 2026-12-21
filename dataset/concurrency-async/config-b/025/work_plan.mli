type job = {
  id : string;
  dependencies : string list;
  max_attempts : int;
  retry_delay_s : float;
  run : attempt:int -> inputs:(string * string) list ->
    (string, string) result Lwt.t;
}

type state =
  | Pending
  | Ready
  | Running of { attempt : int }
  | Waiting_retry of { attempt : int; error : string; delay_s : float }
  | Succeeded of { attempt : int; value : string }
  | Failed of { attempt : int; error : string }
  | Blocked of { failed_dependency : string }
  | Cancelled of { attempts : int }

type item = {
  id : string;
  state : state;
  attempts : int;
  result : string option;
  last_error : string option;
}

type transition = {
  sequence : int;
  id : string;
  previous : state;
  current : state;
  attempt : int option;
}

type plan_error =
  | Invalid_max_parallel of int
  | Duplicate_id of string
  | Missing_dependency of { job : string; dependency : string }
  | Invalid_max_attempts of { job : string; value : int }
  | Invalid_retry_delay of { job : string; value : float }
  | Cycle of { unresolved : string list }

val string_of_plan_error : plan_error -> string
val string_of_state : state -> string

type handle

(** Valida interamente il piano prima di eseguire callback.
    Gli eventi sono numerati da 1, globalmente per handle.
    [Cycle.unresolved] contiene i nodi non eliminati dall'ordinamento
    topologico: comprende un ciclo e può comprenderne i discendenti.
    Il ritardo deve essere finito e non negativo. *)
val start :
  max_parallel:int ->
  on_transition:(transition -> unit) ->
  job list -> (handle, plan_error) result

(** Copia immutabile nell'ordine del piano. *)
val snapshot : handle -> item list

(** Richiede cancellazione; il coordinatore la applica al prossimo turno.
    Dopo la richiesta non avvia altri tentativi. Idempotente. *)
val cancel : handle -> unit

(** Ogni chiamata osserva lo stesso riepilogo. Cancellare la promessa
    restituita non cancella l'esecuzione: usare [cancel].
    Il completamento attende anche la chiusura delle operazioni cancellate.
    Una callback che termina autonomamente con [Lwt.Canceled] richiede
    la cancellazione dell'intero piano, anziché un retry. *)
val await : handle -> item list Lwt.t
