(** Importi in centesimi. Non sono necessarie librerie oltre a Stdlib. *)
type id = string

type riga_ordine = { id_riga : id; quantita : int; prezzo : int64 }
type ordine = { id_ordine : id; fornitore : id; righe : riga_ordine list }
type riga_fattura = { ordine : id; riga : id; quantita : int; prezzo : int64 }
type fattura = { id_fattura : id; fornitore : id; scadenza : int; righe : riga_fattura list }
type pagamento = { id_pagamento : id; fattura : id; importo : int64 }
type proposta = { fornitore : id; giorno : int; budget : int64 }

type evento =
  | Apertura_ordine of ordine
  | Ricezione of { ordine : id; riga : id; quantita : int }
  | Acquisizione_fattura of fattura
  | Annullamento_fattura of id
  | Registrazione_pagamento of pagamento
  | Richiesta_proposta of proposta

type stato_fattura = In_attesa | Approvata | Saldata | Annullata

type motivo_rifiuto =
  | Identificativo_duplicato of string
  | Riferimento_inesistente of string
  | Fornitore_incoerente of string
  | Dato_non_valido of string
  | Quantita_eccessiva
  | Stato_non_valido
  | Pagamenti_presenti
  | Importo_eccessivo
  | Importo_non_rappresentabile

type assegnazione = { fattura : id; importo : int64 }
type risultato_proposta = { assegnazioni : assegnazione list; budget_inutilizzato : int64 }
type esito = Accettato | Proposta of risultato_proposta | Rifiutato of motivo_rifiuto

type motivo_attesa =
  | Prezzo_differente of { ordinato : int64; fatturato : int64 }
  | Disponibilita_insufficiente of { richiesta : int; disponibile : int }

type attesa_riga = { ordine : id; riga : id; motivi : motivo_attesa list }
type vista_fattura = {
  fattura : fattura;
  stato : stato_fattura;
  totale : int64;
  pagato : int64;
  residuo : int64;
  attese : attesa_riga list;
}
type vista_riga_ordine = {
  id_riga : id; ordinata : int; ricevuta : int; riservata : int; prezzo : int64
}
type vista_ordine = { id_ordine : id; fornitore : id; righe : vista_riga_ordine list }

type stato
val vuoto : stato
val applica : stato -> evento -> stato * esito
val fatture : stato -> vista_fattura list
val ordini : stato -> vista_ordine list
(** Somma dei residui delle fatture approvate o saldate del fornitore.
    Solleva [Invalid_argument] se la somma non è rappresentabile in int64. *)
val debito_residuo : stato -> id -> int64
