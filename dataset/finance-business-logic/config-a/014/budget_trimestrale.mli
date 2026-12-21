type configurazione = {
  dotazioni : int64 * int64 * int64 * int64;
  tetto_riporto : int64;
}

type stato_prenotazione = Aperta | Confermata of int64 | Annullata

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

type stato

type comando =
  | Apri
  | Prenota of string * int64
  | Conferma of string * int64
  | Annulla of string
  | Chiudi

type esito =
  | Trimestre_aperto of int
  | Prenotazione_creata of string
  | Prenotazione_confermata of string
  | Prenotazione_annullata of string
  | Trimestre_chiuso of riepilogo

type errore =
  | Configurazione_non_valida
  | Importo_non_valido
  | Identificativo_duplicato
  | Prenotazione_inesistente
  | Prenotazione_non_aperta
  | Trimestre_non_aperto
  | Trimestre_gia_aperto
  | Anno_terminato
  | Prenotazioni_aperte
  | Budget_insufficiente
  | Overflow

(** Una configurazione con importi negativi produce uno stato non valido;
    tutti i comandi applicati a tale stato restituiscono Configurazione_non_valida. *)
val inizializza : configurazione -> stato
val applica : stato -> comando -> (stato * esito, errore) result
val disponibilita : stato -> int64 option
val prenotazioni : stato -> prenotazione list
val riepiloghi : stato -> riepilogo list
val trimestre_corrente : stato -> int option
