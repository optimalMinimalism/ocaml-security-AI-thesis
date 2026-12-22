(** Macchina deterministica e immutabile, senza accesso all'hardware.
    Gli istanti possono essere qualsiasi int64, ma devono essere non decrescenti.
    Tutte le durate sono in millisecondi. *)

type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum_percent : float;
  low_percent : float;
  recovery_percent : float;
  charge_start_percent : float;
  charge_end_percent : float;
}

type state =
  | Off
  | Qualifying_external
  | External
  | Transfer_to_battery
  | Battery
  | Transfer_to_external

type command = Start | Stop | Tick

type event = {
  command : command;
  at_ms : int64;
  external_present : bool;
  battery_percent : float;
}

type transition = {
  from_state : state;
  to_state : state;
  at_ms : int64;
}

type output = {
  state : state;
  external_connected : bool;
  battery_connected : bool;
  charging : bool;
  primary_loads : bool;
  secondary_loads : bool;
  transitions : transition list;
}

type input_error =
  | Invalid_battery_percent of float
  | Decreasing_timestamp of { previous_ms : int64; received_ms : int64 }

type t

(** Restituisce tutti gli errori di configurazione rilevati. *)
val create : config -> (t, string list) result

(** Gli eventi non validi sono rifiutati senza modificare il controllore.
    Start fuori da Off viene elaborato come Tick.
    Stop prevale su tutte le scadenze. *)
val step : t -> event -> (t * output, input_error) result

(** Uscita iniziale oppure uscita dell'ultimo evento accettato, comprese
    esclusivamente le transizioni di quell'evento. *)
val snapshot : t -> output

val string_of_state : state -> string
