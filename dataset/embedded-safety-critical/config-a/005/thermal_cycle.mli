(** Controllore puro e deterministico. Tutti gli indici di fase partono da zero.
    Gli stati sono immutabili: un errore non modifica lo stato ricevuto. *)

type phase = {
  name : string;
  target : float;
  rate : float;
  tolerance : float;
  stabilization_ticks : int;
  holding_ticks : int;
}

type recipe = phase list

type config = {
  tick_period_ms : int;
  max_reading_age_ticks : int;
  enabled_probes : string list;
  deadband : float;
}

type command =
  | Readings of (string * float) list
  | Tick
  | Start
  | Pause
  | Resume

type status = Inactive | Active | Completed

type substate = Ramp | Stabilization | Holding

type suspension_reason = Operator_pause | Probes_unavailable

type phase_info = { index : int; definition : phase }

type snapshot = {
  tick : int;
  status : status;
  phase : phase_info option;
  substate : substate option;
  suspension_reasons : suspension_reason list;
  process_temperature : float option;
  reference : float option;
  stabilization_count : int;
  holding_count : int;
  heater : bool;
  fan : bool;
}

type event =
  | Cycle_started
  | Phase_started of phase_info
  | Substate_changed of {
      from_phase : int;
      from_substate : substate;
      to_phase : int;
      to_substate : substate;
    }
  | Suspended of suspension_reason list
  | Resumed
  | Phase_completed of phase_info
  | Cycle_completed

(** Stato interno astratto, comprendente anche timestamp e valori delle sonde. *)
type t

(** Richiede ricetta non vuota, sonde abilitate uniche e non vuote,
    periodo positivo, età massima non negativa, durate positive,
    rate/tolleranza/banda morta positivi e float finiti.
    Il nome di una sonda non può essere vuoto. *)
val create : config -> recipe -> (t, string) result

(** Readings è atomico e aggiorna solo le sonde elencate al tick corrente.
    Sonde sconosciute, duplicate o valori non finiti producono errore.
    Start richiede Inactive e misura disponibile. Pause/Resume sono ammessi
    solo durante Active, anche in sospensione, e sono idempotenti.
    Tick e Readings sono ammessi in tutti gli stati.

    Ogni Tick aggiorna prima l'età delle letture. Gli eventi di sospensione
    precedono eventuali eventi del passo del sottostato. Nessun comando
    diverso da Tick avanza rampa o contatori.

    Phase_started segnala l'ingresso iniziale in Ramp. Tra fasi successive,
    Phase_completed precede Phase_started e Substate_changed. Dopo l'ultima
    fase vengono emessi Phase_completed e Cycle_completed.
    Suspended/Resumed descrivono esclusivamente cambiamenti della condizione
    complessiva: cambiare le ragioni senza cambiarla non emette tali eventi.
    Il superamento del massimo tick rappresentabile produce un errore. *)
val step : t -> command -> (t * snapshot * event list, string) result

(** Non avanza il tempo. In Completed conserva i dati dell'ultima fase;
    le ragioni di sospensione sono vuote fuori da Active. *)
val snapshot : t -> snapshot
