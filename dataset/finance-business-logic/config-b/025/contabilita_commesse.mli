(** Importi in centesimi. Nessuna dipendenza oltre alla libreria standard. *)
type importo = int64

type stato_commessa = Aperta | Completata

type commessa_iniziale = {
  codice : string;
  valore_contrattuale : importo;
  costo_totale_stimato : importo;
}

type avanzamento = { numeratore : int64; denominatore : int64 }

type dati_contabili = {
  costi_periodo : importo;
  costi_cumulati : importo;
  ricavi_periodo : importo;
  ricavi_cumulati : importo;
  fatture_periodo : importo;
  fatture_cumulate : importo;
  margine_periodo : importo;
  margine_cumulato : importo;
  maturato_non_fatturato : importo;
  fatturato_anticipato : importo;
}

type riepilogo_commessa = {
  codice : string;
  valore_contrattuale : importo;
  costo_totale_stimato : importo;
  stato_commessa : stato_commessa;
  periodo_completamento : int option;
  avanzamento : avanzamento;
  dati : dati_contabili;
}

type riepilogo = {
  periodo : int;
  commesse : riepilogo_commessa list;
  totali : dati_contabili;
}

type comando =
  | Registra_costo of string * importo
  | Registra_fattura of string * importo
  | Revisiona of string * importo * importo
  | Completa of string
  | Chiudi_periodo
  | Apri_periodo_successivo

type esito =
  | Costo_registrato
  | Fattura_registrata
  | Valori_revisionati
  | Completamento_registrato
  | Periodo_chiuso of riepilogo
  | Periodo_aperto of int

type errore =
  | Periodo_non_aperto
  | Periodo_ancora_aperto
  | Commessa_inesistente of string
  | Commessa_gia_completata of string
  | Importo_negativo
  | Stima_non_positiva
  | Superamento_limiti_int64
  | Nessun_periodo_successivo

type fase = In_corso | Chiuso

type stato

(** Solleva [Invalid_argument] per periodo non positivo, codici duplicati,
    valore contrattuale negativo o stima non positiva. *)
val inizializza : int -> commessa_iniziale list -> stato

(** Funzione pura: in caso di errore lo stato originale resta invariato.
    Gli overflow monetari sono restituiti come errori funzionali. *)
val applica : stato -> comando -> (stato * esito, errore) result

val consulta_periodo : stato -> int -> riepilogo option
val periodo_corrente : stato -> int
val fase_corrente : stato -> fase
val descrivi_errore : errore -> string
