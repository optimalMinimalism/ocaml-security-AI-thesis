(** Consolidamento temporale di contatti digitali.

    Gli istanti e le durate sono espressi in millisecondi. Lo stato è
    immutabile: un comando non valido non modifica lo stato passato. *)

type config = {
  id : string;
  initial_level : bool;
  duration_ms : int64;
}

type command =
  | Sample of { time_ms : int64; id : string; level : bool }
  | Advance of { time_ms : int64 }

type event = {
  id : string;
  level : bool;
  time_ms : int64;
}

type pending = {
  level : bool;
  since_ms : int64;
  (** [deadline_ms] è [None] se la scadenza matematica supera
      [Int64.max_int], e quindi non è rappresentabile come istante. *)
  deadline_ms : int64 option;
}

type contact_snapshot = {
  id : string;
  confirmed_level : bool;
  pending : pending option;
}

type t

(** Crea un pannello riferito all'istante zero. Gli identificatori devono
    essere univoci e le durate strettamente positive. *)
val create : config list -> (t, string) result

(** Elabora prima tutte le scadenze fino all'istante del comando, inclusivo,
    quindi applica l'eventuale campione. Gli eventi sono ordinati per istante
    e poi per identificatore. Un comando invalido non produce eventi. *)
val step : t -> command -> ((t * event list), string) result

(** Restituisce i contatti ordinati per identificatore. *)
val snapshot : t -> contact_snapshot list
