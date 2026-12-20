(** Consolidamento temporale di contatti digitali.
    Gli istanti e le durate sono espressi in millisecondi.
    Il modulo usa esclusivamente la libreria standard. *)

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
  confirmed_at_ms : int64;
}

type pending_change = {
  level : bool;
  since_ms : int64;
}

type contact_snapshot = {
  id : string;
  debounce_ms : int64;
  confirmed_level : bool;
  observed_level : bool;
  pending : pending_change option;
}

type snapshot = {
  at_ms : int64;
  contacts : contact_snapshot list;
}

type t
(** Stato immutabile del pannello. *)

val create : config list -> (t, string) result
(** Crea lo stato iniziale all'istante zero.
    Rifiuta identificatori duplicati e durate non positive.
    Una configurazione vuota è valida. *)

val step : t -> command -> (t * event list, string) result
(** Prima applica tutte le conferme maturate entro l'istante del comando,
    poi applica l'eventuale campione. Gli eventi sono ordinati per istante
    e quindi per identificatore secondo [String.compare].
    Rifiuta tempi negativi, tempi regressivi e identificatori sconosciuti.
    In caso di errore lo stato originale resta utilizzabile.
    Comandi allo stesso istante sono elaborati nell'ordine delle chiamate. *)

val snapshot : t -> snapshot
(** Fotografia all'ultimo istante elaborato, ordinata per identificatore.
    Una variazione pendente matura dopo [debounce_ms] da [since_ms].
    Se tale istante supera [Int64.max_int], resta pendente per tutti gli
    istanti rappresentabili; il calcolo non causa overflow. *)
