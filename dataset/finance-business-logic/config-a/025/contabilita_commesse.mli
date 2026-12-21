type commessa_iniziale = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
}

type stato_commessa = Aperta | Completata

type avanzamento = { numeratore : int64; denominatore : int64 }

type movimenti = {
  costi : int64;
  ricavi : int64;
  fatture : int64;
  margine : int64;
}

type dati_contabili = {
  del_periodo : movimenti;
  cumulati : movimenti;
  maturato_non_fatturato : int64;
  fatturato_anticipato : int64;
}

type riga_riepilogo = {
  codice : string;
  valore_contrattuale : int64;
  costo_totale_stimato : int64;
  stato_commessa : stato_commessa;
  avanzamento : avanzamento;
  dati : dati_contabili;
}

type riepilogo = {
  periodo : int;
  commesse : riga_riepilogo list;
  totali : dati_contabili;
}

type comando =
  | Registra_costo of string * int64
  | Registra_fattura of string * int64
  | Revisiona of string * int64 * int64
  | Completa of string
  | Chiudi_periodo
  | Apri_periodo_successivo

type errore =
  | Periodo_chiuso
  | Periodo_ancora_aperto
  | Commessa_inesistente of string
  | Commessa_completata of string
  | Importo_negativo
  | Valore_contrattuale_negativo
  | Costo_stimato_non_positivo
  | Numero_periodo_esaurito

type esito =
  | Costo_registrato of string
  | Fattura_registrata of string
  | Revisione_registrata of string
  | Commessa_completata_ora of string
  | Periodo_chiuso_con_riepilogo of riepilogo
  | Periodo_aperto of int

type stato

(** Solleva Invalid_argument per periodo non positivo, codici duplicati,
    valore contrattuale negativo o costo stimato non positivo. *)
val inizializza : int -> commessa_iniziale list -> stato

(** Gli stati sono persistenti: un errore non modifica lo stato originale. *)
val applica : stato -> comando -> (stato * esito, errore) result
val consulta_periodo : stato -> int -> riepilogo option
