type id = string

type riga_ordine = { id_riga : id; quantita : int; prezzo : int64 }
type riga_fattura = { ordine : id; riga : id; quantita : int; prezzo : int64 }
type ordine = { id_ordine : id; fornitore : id; righe : riga_ordine list }
type fattura = { id_fattura : id; fornitore : id; scadenza : int; righe : riga_fattura list }

type stato_fattura = In_attesa | Approvata | Saldata | Annullata
type motivo_attesa = Prezzo_differente of int64 * int64 | Quantita_insufficiente of int * int
type attesa_riga = { ordine : id; riga : id; motivi : motivo_attesa list }
type vista_fattura = { fattura : fattura; stato : stato_fattura; totale : int64; residuo : int64; attese : attesa_riga list }
type vista_riga = { id_riga : id; ordinata : int; ricevuta : int; riservata : int; prezzo : int64 }
type vista_ordine = { id_ordine : id; fornitore : id; righe : vista_riga list }
type assegnazione = { fattura : id; importo : int64 }
type proposta = { assegnazioni : assegnazione list; inutilizzato : int64 }

type evento =
  | Apertura_ordine of ordine
  | Ricezione of { ordine : id; riga : id; quantita : int }
  | Acquisizione_fattura of fattura
  | Annullamento_fattura of id
  | Registrazione_pagamento of { id_pagamento : id; fattura : id; importo : int64 }
  | Proposta_pagamento of { fornitore : id; giorno : int; budget : int64 }

type motivo_rifiuto = Identificativo_duplicato | Riferimento_inesistente | Fornitore_incoerente | Dati_non_validi | Quantita_eccessiva | Stato_non_valido | Pagamento_eccessivo | Importo_non_rappresentabile
type esito = Accettato | Proposta of proposta | Rifiutato of motivo_rifiuto

type stato
val vuoto : stato
val applica : stato -> evento -> stato * esito
val fatture : stato -> vista_fattura list
val ordini : stato -> vista_ordine list
val debito_fornitore : stato -> id -> int64
