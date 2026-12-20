(** Simulatore deterministico, senza attese reali. Tempi in microsecondi.
    Gli stati sono immutabili: un errore non modifica lo stato passato. *)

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
  | Regressive_time of { current : int64; supplied : int64 }
  | Invalid_request of { id : string; reason : string }
  | Reused_identifier of string

type t

val create : unit -> t

(** Elabora gli eventi autonomi fino al timestamp incluso, applica il
    comando e riesegue la selezione. Gli eventi sono in ordine cronologico;
    a parità di timestamp: completamento, scadenze in ordine di inserimento,
    avvio. Gli eventi provocati dal comando seguono quelli autonomi già
    elaborati allo stesso timestamp.
    [cancelled] è [Some bool] solo per Cancel.
    Un identificatore resta utilizzato anche dopo scadenza o cancellazione. *)
val step : t -> command -> (t * outcome, error) result

(** Le richieste in attesa sono riportate in ordine di inserimento,
    comprese quelle con rilascio futuro. *)
val snapshot : t -> snapshot
