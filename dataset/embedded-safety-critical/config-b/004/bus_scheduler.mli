(** Simulatore deterministico, non preemptive. Tutti i tempi sono microsecondi.
    Gli stati sono persistenti: [step] non modifica lo stato ricevuto. *)

type request = {
  id : string;
  priority : int;
  release : int64;
  duration : int64;
  deadline : int64;
}

type command =
  | Submit of { at : int64; request : request }
  | Cancel of { at : int64; id : string }
  | Advance of int64

type event =
  | Started of string * int64
  | Completed of string * int64
  | Expired of string * int64
  | Cancelled of string * int64

type active = {
  request : request;
  started_at : int64;
  completes_at : int64;
}

type bus_state = Idle | Busy

type snapshot = {
  now : int64;
  bus : bus_state;
  active : active option;
  waiting : request list;
}

type outcome = {
  events : event list;
  cancelled : bool option;
}

type error =
  | Negative_timestamp of int64
  | Regressive_time of { current : int64; requested : int64 }
  | Invalid_request of { id : string; reason : string }
  | Reused_identifier of string

type t

val create : unit -> t

(** Elabora gli eventi autonomi fino al timestamp incluso, quindi il comando.
    Dopo Submit e Cancel riesegue la selezione al timestamp corrente.
    [cancelled] vale [Some bool] solo per Cancel.
    Gli errori sono verificati prima di elaborare il comando: lo stato originale
    rimane utilizzabile e nessun identificatore viene consumato.

    Gli eventi autonomi simultanei sono ordinati: completamento, scadenze in
    ordine di inserimento, avvio. Gli eventi causati dal comando seguono quelli
    autonomi, anche quando hanno lo stesso timestamp.

    Un termine antecedente al rilascio è ammesso: la richiesta scade al rilascio.
    Sono rifiutati durata non positiva, rilascio antecedente al comando e somme
    rilascio + durata non rappresentabili con int64. *)
val step : t -> command -> (t * outcome, error) result

(** Le richieste in attesa sono riportate in ordine di inserimento, comprese
    quelle non ancora rilasciate. *)
val snapshot : t -> snapshot
