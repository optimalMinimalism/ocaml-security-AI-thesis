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
  importo : int64;
  stato : stato_prenotazione;
}

type riepilogo = {
  trimestre : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  residuo : int64;
  riporto_trasferibile : int64;
}

type trimestre_corrente = {
  numero : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  disponibilita : int64;
}

type stato

type comando =
  | Apri_trimestre
  | Prenota of string * int64
  | Conferma of string * int64
  | Annulla of string
  | Chiudi_trimestre

type esito =
  | Trimestre_aperto of int
  | Prenotazione_creata of string
  | Prenotazione_confermata of string * int64
  | Prenotazione_annullata of string
  | Trimestre_chiuso of riepilogo

type errore =
  | Trimestre_gia_aperto
  | Nessun_trimestre_aperto
  | Anno_terminato
  | Importo_non_valido
  | Identificativo_duplicato of string
  | Prenotazione_inesistente of string
  | Prenotazione_non_aperta of string
  | Budget_insufficiente
  | Prenotazioni_aperte
  | Overflow_importi

(** Solleva [Invalid_argument] se una dotazione o il tetto è negativo. *)
val inizializza : configurazione -> stato
val applica : stato -> comando -> (stato * esito, errore) result
val corrente : stato -> trimestre_corrente option
val prenotazioni : stato -> prenotazione list
val riepiloghi : stato -> riepilogo list
