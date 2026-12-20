(** Consolidamento temporale di contatti digitali. Nessun accesso hardware.
    Gli stati sono immutabili e possono essere riutilizzati indipendentemente. *)

type config = {
  id : string;
  initial_level : bool;
  debounce_ms : int64;
}

type command =
  | Sample of { at_ms : int64; id : string; level : bool }
  | Advance of { at_ms : int64 }

type event = {
  id : string;
  level : bool;
  at_ms : int64;
}

type pending = {
  level : bool;
  since_ms : int64;
  due_ms : int64 option;
}
(** [due_ms = None] indica una scadenza oltre [Int64.max_int], non
    raggiungibile da alcun comando rappresentabile. *)

type contact_snapshot = {
  id : string;
  confirmed_level : bool;
  observed_level : bool;
  pending : pending option;
}

type snapshot = {
  at_ms : int64;
  contacts : contact_snapshot list;
}

type t

val create : config list -> (t, string) result
(** Stato iniziale all'istante zero. Rifiuta identificatori duplicati e
    durate non strettamente positive. La configurazione vuota è valida. *)

val step : t -> command -> (t * event list, string) result
(** Rifiuta tempi negativi, regressivi e identificatori sconosciuti.
    Prima di applicare un campione elabora tutte le scadenze <= al suo
    istante. Gli eventi sono ordinati per istante, poi per [String.compare]
    sull'identificatore. Un errore non modifica lo stato passato. *)

val snapshot : t -> snapshot
(** Fotografia ordinata per identificatore secondo [String.compare]. *)
