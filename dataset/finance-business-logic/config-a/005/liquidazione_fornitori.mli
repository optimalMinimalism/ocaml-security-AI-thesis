(** OCaml 5.x, solo Stdlib. Tutte le operazioni sono pure. *)
type stato
type stato_fattura = In_attesa | Approvata | Saldata | Annullata

type riga_ordine = {
  id_riga : string;
  quantita : int;
  prezzo_unitario : int64;
}
type ordine = {
  id_ordine : string;
  fornitore : string;
  righe : riga_ordine list;
}
type riferimento = { ordine : string; riga : string }
type riga_fattura = {
  riferimento : riferimento;
  quantita_fatturata : int;
  prezzo_fatturato : int64;
}
type fattura = {
  id_fattura : string;
  fornitore_fattura : string;
  scadenza : int;
  righe_fattura : riga_fattura list;
}
type pagamento = {
  id_pagamento : string;
  fattura : string;
  importo : int64;
}
type richiesta_proposta = {
  fornitore_proposta : string;
  giorno : int;
  budget : int64;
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
(** Prezzi: ordinato, fatturato. Quantità: richiesta, disponibile. *)
type assegnazione = { fattura_suggerita : string; importo_suggerito : int64 }
type proposta = { assegnazioni : assegnazione list; budget_inutilizzato : int64 }
type accettazione =
  | Operazione_eseguita of { fatture_approvate : string list }
  | Proposta_calcolata of proposta
type esito = Accettato of accettazione | Rifiutato of errore

type vista_riga = {
  identificativo_riga : string;
  ordinate : int;
  ricevute : int;
  riservate : int;
  prezzo_ordinato : int64;
}
type vista_ordine = {
  identificativo_ordine : string;
  fornitore_ordine : string;
  quantita_righe : vista_riga list;
}
type vista_fattura = {
  dati : fattura;
  stato_fattura : stato_fattura;
  totale : int64;
  pagato : int64;
  residuo : int64;
  motivi_attesa : motivo_attesa list;
}

val iniziale : stato
val applica : stato -> evento -> stato * esito
(** Un rifiuto restituisce lo stesso stato. Le approvazioni riportate
    nell'esito seguono l'ordine di acquisizione. *)
val ordini : stato -> vista_ordine list
val fatture : stato -> vista_fattura list
val pagamenti : stato -> pagamento list
val debito_fornitore : stato -> string -> int64
val debiti : stato -> (string * int64) list
(** Consultazioni ordinate per identificativo; righe e motivi per riferimento.
    [debiti] include i fornitori presenti negli ordini, anche con debito zero.
    Il residuo di una fattura è totale meno pagato anche se in attesa o annullata;
    solo Approvata e Saldata concorrono al debito. *)
