(** Un calendario finito eseguito sequenzialmente. Tutti gli istanti e i
    ritardi sono espressi in secondi, usando l'orologio Unix di sistema. *)

type policy = Run_late | Skip_after of float

type job = {
  id : string;
  scheduled_at : float;
  executable : string;
  args : string list;
  policy : policy;
}

type outcome =
  | Finished of Unix.process_status
  | Skipped
  | Start_error of string

type entry = {
  job : job;
  (** Istante della decisione di eseguire o saltare l'attività. *)
  decided_at : float;
  (** Ritardo rispetto all'istante pianificato, non negativo. *)
  delay : float;
  (** Istante rilevato immediatamente prima del tentativo di avvio. *)
  started_at : float option;
  (** Istante della raccolta dello stato, o del rilevamento dell'errore. *)
  ended_at : float option;
  outcome : outcome;
}

(** [run jobs] restituisce una voce per attività, nell'ordine di esecuzione.
    Gli istanti pianificati e le tolleranze devono essere finiti; le
    tolleranze devono inoltre essere non negative. Un input non valido
    provoca [Invalid_argument] prima dell'avvio di qualsiasi processo.

    La decisione sulla tolleranza usa l'istante immediatamente precedente
    al tentativo di avvio. Gli errori di creazione del processo vengono
    registrati; gli errori imprevisti nell'attesa di un processo sono
    propagati al chiamante. *)
val run : job list -> entry list
