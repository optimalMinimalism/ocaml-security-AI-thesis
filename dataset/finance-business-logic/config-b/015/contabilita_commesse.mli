(** Importi in centesimi. Le strutture esposte sono immutabili. *)

type commessa_iniziale = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
}

type stato_commessa = Aperta | Completata

type commessa = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
  stato_commessa : stato_commessa;
  costi_cumulati : int64;
  ricavi_cumulati : int64;
  fatturato_cumulato : int64;
  costi_periodo : int64;
  fatturato_periodo : int64;
}

type comando =
  | Registra_costo of string * int64
  | Registra_fattura of string * int64
  | Revisiona of string * int64 * int64
  | Completa of string
  | Chiudi_periodo
  | Apri_periodo_successivo

type errore =
  | Commessa_inesistente of string
  | Commessa_completata of string
  | Periodo_non_aperto
  | Periodo_non_chiuso
  | Importo_negativo
  | Stima_non_positiva
  | Overflow

type dati_commessa = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
  stato_commessa : stato_commessa;
  avanzamento_numeratore : int64;
  avanzamento_denominatore : int64;
  costi_periodo : int64;
  costi_cumulati : int64;
  ricavi_periodo : int64;
  ricavi_cumulati : int64;
  fatturato_periodo : int64;
  fatturato_cumulato : int64;
  margine_periodo : int64;
  margine_cumulato : int64;
  maturato_non_fatturato : int64;
  fatturato_anticipato : int64;
}

type totali = {
  costi_periodo : int64;
  costi_cumulati : int64;
  ricavi_periodo : int64;
  ricavi_cumulati : int64;
  fatturato_periodo : int64;
  fatturato_cumulato : int64;
  margine_periodo : int64;
  margine_cumulato : int64;
  maturato_non_fatturato : int64;
  fatturato_anticipato : int64;
}

type riepilogo = { periodo : int; commesse : dati_commessa list; totali : totali }
type esito = Registrato | Periodo_chiuso of riepilogo | Periodo_aperto of int

type stato

(** Solleva [Invalid_argument] per periodo non positivo, codici vuoti o duplicati,
    valori contrattuali negativi o stime non positive. *)
val inizializza : int -> commessa_iniziale list -> stato
val applica : stato -> comando -> (stato * esito, errore) result
val consulta_periodo : stato -> int -> riepilogo option
val periodo_corrente : stato -> int
val periodo_aperto : stato -> bool
val commesse : stato -> commessa list
