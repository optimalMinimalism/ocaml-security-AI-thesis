type stato_fattura = In_attesa | Approvata | Saldata | Annullata

type riga_ordine = {
  id_riga : string; quantita : int; prezzo_unitario : int64;
}
type ordine = {
  id_ordine : string; fornitore : string; righe : riga_ordine list;
}
type riferimento = { ordine : string; riga : string }
type riga_fattura = {
  riferimento : riferimento;
  quantita_fatturata : int;
  prezzo_fatturato : int64;
}
type fattura = {
  id_fattura : string; fornitore_fattura : string;
  scadenza : int; righe_fattura : riga_fattura list;
}
type pagamento = { id_pagamento : string; fattura : string; importo : int64 }
type richiesta_proposta = {
  fornitore_proposta : string; giorno : int; budget : int64;
}
type evento =
  | Apertura_ordine of ordine
  | Ricezione of riferimento * int
  | Acquisizione_fattura of fattura
  | Annullamento_fattura of string
  | Registrazione_pagamento of pagamento
  | Richiesta_proposta of richiesta_proposta

type errore =
  | Identificativo_duplicato of string * string
  | Riferimento_inesistente of string * string
  | Dati_non_validi of string
  | Fornitore_incoerente of riferimento
  | Ricezione_eccessiva of riferimento * int
  | Fattura_non_pagabile of string
  | Pagamento_eccessivo of int64
  | Fattura_con_pagamenti of string
  | Fattura_gia_annullata of string

type motivo_attesa =
  | Prezzo_differente of riferimento * int64 * int64
  | Quantita_insufficiente of riferimento * int * int

type assegnazione = { fattura_suggerita : string; importo_suggerito : int64 }
type proposta = { assegnazioni : assegnazione list; budget_inutilizzato : int64 }
type accettazione =
  | Operazione_eseguita of { fatture_approvate : string list }
  | Proposta_calcolata of proposta
type esito = Accettato of accettazione | Rifiutato of errore

type vista_riga = {
  identificativo_riga : string; ordinate : int; reçues_unused : unit;
  recues_unused : unit;
  ricevute : int; riservate : int; prezzo_ordinato : int64;
}
