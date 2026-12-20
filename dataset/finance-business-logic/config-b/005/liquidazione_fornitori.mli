(** Liquidazione fornitori: stato persistente, importi in centesimi.
    Dipendenze runtime: soltanto Stdlib di OCaml 5.x. *)

type identificativo = string

type riferimento = {
  ordine : identificativo;
  riga : identificativo;
}

type riga_ordine = {
  id_riga : identificativo;
  quantita : int;
  prezzo_unitario : int64;
}

type ordine = {
  id_ordine : identificativo;
  fornitore_ordine : identificativo;
  righe_ordine : riga_ordine list;
}

type riga_fattura = {
  riferimento : riferimento;
  quantita_fatturata : int;
  prezzo_fatturato : int64;
}

type fattura = {
  id_fattura : identificativo;
  fornitore_fattura : identificativo;
  scadenza : int;
  righe_fattura : riga_fattura list;
}

type ricezione = { riferimento_ricezione : riferimento; quantita_ricevuta : int }
type pagamento = {
  id_pagamento : identificativo;
  fattura_pagata : identificativo;
  importo : int64;
}
type richiesta_proposta = {
  fornitore_proposta : identificativo;
  giorno : int;
  budget : int64;
}

type stato_fattura = In_attesa | Approvata | Saldata | Annullata

type motivo_attesa =
  | Prezzo_differente of {
      riferimento : riferimento;
      ordinato : int64;
      fatturato : int64;
    }
  | Quantita_insufficiente of {
      riferimento : riferimento;
      richiesta : int;
      disponibile : int;
    }

type categoria = Ordine | Fattura | Pagamento

type motivo_rifiuto =
  | Identificativo_duplicato of categoria * identificativo
  | Riga_duplicata of riferimento
  | Riferimento_duplicato of riferimento
  | Identificativo_inesistente of categoria * identificativo
  | Riga_inesistente of riferimento
  | Fornitore_incoerente of riferimento
  | Quantita_non_positiva of riferimento
  | Prezzo_non_positivo of riferimento
  | Ricezione_eccessiva of riferimento * int
  | Importo_non_positivo
  | Budget_negativo
  | Importo_eccessivo of int64
  | Stato_non_consentito of identificativo * stato_fattura
  | Fattura_con_pagamenti of identificativo
  | Importo_non_rappresentabile

type assegnazione = { fattura_suggerita : identificativo; importo_suggerito : int64 }
type proposta = { assegnazioni : assegnazione list; budget_inutilizzato : int64 }

type evento =
  | Apertura_ordine of ordine
  | Ricezione_merci of ricezione
  | Acquisizione_fattura of fattura
  | Annullamento_fattura of identificativo
  | Registrazione_pagamento of pagamento
  | Richiesta_proposta of richiesta_proposta

type dettaglio_accettazione = Operazione_eseguita | Proposta_generata of proposta
type esito = Accettato of dettaglio_accettazione | Rifiutato of motivo_rifiuto

type vista_riga_ordine = {
  id_riga_vista : identificativo;
  prezzo_ordinato : int64;
  ordinate : int;
  ricevute : int;
  riservate : int;
  disponibili : int;
  da_ricevere : int;
}

type vista_ordine = { ordine : ordine; quantita_righe : vista_riga_ordine list }

type vista_fattura = {
  fattura : fattura;
  stato_fattura : stato_fattura;
  totale : int64;
  pagato : int64;
  residuo : int64;
  motivi_attesa : motivo_attesa list;
}

type stato
val vuoto : stato
val applica : stato -> evento -> stato * esito

(** Liste ordinate lessicograficamente per identificativo. Anche le righe
    delle viste degli ordini sono ordinate per identificativo locale.
    I motivi seguono l'ordine delle righe della fattura: prima prezzo,
    poi disponibilita. Sono calcolati sulla situazione corrente. *)
val ordini : stato -> vista_ordine list
val fatture : stato -> vista_fattura list
val pagamenti : stato -> pagamento list

(** Il residuo di una fattura e totale meno pagato, anche quando non e
    liquidabile; non coincide necessariamente con un debito esigibile.
    Il debito include esclusivamente Approvata e Saldata.
    Un aggregato non rappresentabile in int64 viene segnalato. *)
val debito_residuo : stato -> identificativo -> (int64, motivo_rifiuto) result
val debiti_residui : stato -> ((identificativo * int64) list, motivo_rifiuto) result
