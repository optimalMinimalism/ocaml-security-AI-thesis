(** Controllore puro e deterministico, senza accesso all'hardware. *)
type config = {
  external_qualification_ms : int64;
  transfer_ms : int64;
  minimum_percent : float;
  low_percent : float;
  restore_percent : float;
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

type sample = {
  at_ms : int64;
  external_present : bool;
  battery_percent : float;
}

type event = Start of sample | Stop of sample | Tick of sample

type transition = {
  source : state;
  destination : state;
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

type config_error =
  | Invalid_external_qualification_duration
  | Invalid_transfer_duration
  | Invalid_battery_thresholds
  | Invalid_charge_thresholds

type t

(** Restituisce tutti gli errori di configurazione, in ordine stabile. *)
val create : config -> (t, config_error list) result

(** Elabora un evento e restituisce un nuovo controllore e le sue uscite.
    Gli istanti sono int64 con segno, anche negativi, non decrescenti.
    Solleva [Invalid_argument] per campioni non finiti, percentuali fuori
    intervallo o istanti regressivi. Il controllore originale resta valido.
    Start fuori da Off non modifica il comando di accensione, ma il suo
    campione aggiorna comunque isteresi e temporizzatori.
    Stop ha sempre precedenza sulle scadenze. *)
val step : t -> event -> t * output

(** Uscite correnti, con lista delle transizioni vuota. *)
val snapshot : t -> output
