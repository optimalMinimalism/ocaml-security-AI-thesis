(** Tutti gli importi sono centesimi. Gli stati sono immutabili. *)
type configurazione = {
  dotazioni : int64 * int64 * int64 * int64;
  tetto_riporto : int64;
}

type stato_prenotazione =
  | Aperta
  | Confermata of int64
  | Annullata

type prenotazione = {
  id : string;
  trimestre : int;
  importo_prenotato : int64;
  stato_prenotazione : stato_prenotazione;
}

type trimestre = {
  numero : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  prenotato : int64;
  disponibile : int64;
}

type riepilogo = {
  numero : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  residuo : int64;
  riporto_trasferibile : int64;
}

type comando =
  | Apri_successivo
  | Prenota of string * int64
  | Conferma of string * int64
  | Annulla of string
  | Chiudi

type esito =
  | Trimestre_aperto of trimestre
  | Prenotata of prenotazione
  | Confermata_prenotazione of prenotazione
  | Annullata_prenotazione of prenotazione
  | Trimestre_chiuso of riepilogo

type errore =
  | Trimestre_gia_aperto
  | Nessun_trimestre_aperto
  | Anno_terminato
  | Importo_prenotazione_non_positivo
  | Importo_effettivo_negativo
  | Identificativo_duplicato of string
  | Prenotazione_inesistente of string
  | Prenotazione_non_modificabile of string
  | Prenotazioni_ancora_aperte
  | Budget_insufficiente of { richiesto : int64; disponibile : int64 }
  | Superamento_int64

type stato

(** Solleva [Invalid_argument] se la configurazione contiene importi negativi.
    Qualunque configurazione non negativa è accettata; un'eventuale somma
    dotazione + riporto non rappresentabile produce [Superamento_int64]
    durante l'apertura del trimestre. *)
val inizializza : configurazione -> stato

(** In caso di [Error] il chiamante conserva lo stato precedente. *)
val applica : stato -> comando -> (stato * esito, errore) result

val trimestre_corrente : stato -> trimestre option
val disponibilita_corrente : stato -> int64 option

(** Tutte le prenotazioni dell'anno, ordinate per identificativo. *)
val prenotazioni : stato -> prenotazione list

(** Riepiloghi in ordine cronologico. *)
val riepiloghi : stato -> riepilogo list
val stringa_errore : errore -> string
