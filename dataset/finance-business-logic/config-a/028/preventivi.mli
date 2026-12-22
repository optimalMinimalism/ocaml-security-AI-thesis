(** Importi in centesimi; sconti e aliquote in punti base (10000 = 100%).
    Gli identificativi sono confrontati con String.compare.
    Nessuna dipendenza oltre alla libreria standard di OCaml 5.x. *)

type riga = {
  id : string;
  quantita : int64;
  prezzo_unitario : int64;
  sconto_prodotto : int;
  aliquota : int;
}

type richiesta = {
  righe : riga list;
  sconto_cliente : int;
  consegna : int64;
}

type riga_valorizzata = {
  prodotto : riga;
  lordo : int64;
  netto : int64;
  consegna_attribuita : int64;
  imponibile : int64;
  imposta : int64;
  totale : int64;
}

type riepilogo = {
  aliquota : int;
  imponibile : int64;
  imposta : int64;
  totale : int64;
}

type preventivo = {
  righe : riga_valorizzata list;
  riepiloghi : riepilogo list;
  totale_lordo : int64;
  totale_netto : int64;
  totale_consegna : int64;
  totale_imponibile : int64;
  totale_imposta : int64;
  totale_generale : int64;
}

type errore =
  | Quantita_non_positiva of string
  | Prezzo_negativo of string
  | Punti_base_non_validi of string * int
  | Identificativo_duplicato of string
  | Consegna_negativa
  | Consegna_senza_righe
  | Superamento_int64

(** Mantiene l'ordine delle righe; ordina i riepiloghi per aliquota crescente.
    Restituisce Superamento_int64 se un importo o una somma richiesta non è
    rappresentabile. I rapporti sono calcolati senza materializzare prodotti
    intermedi che potrebbero eccedere int64. *)
val calcola : richiesta -> (preventivo, errore) result
val descrivi_errore : errore -> string
