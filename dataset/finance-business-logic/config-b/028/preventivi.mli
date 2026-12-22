(** Importi in centesimi; aliquote e sconti in punti base. *)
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

type importi = {
  imponibile : int64;
  imposta : int64;
  totale : int64;
}

type riga_valorizzata = {
  prodotto : riga;
  lordo : int64;
  netto : int64;
  consegna_attribuita : int64;
  importi : importi;
}

type riepilogo = {
  aliquota : int;
  importi : importi;
}

type preventivo = {
  righe : riga_valorizzata list;
  riepiloghi : riepilogo list;
  totale_generale : importi;
}

type errore =
  | Dato_non_valido of string
  | Identificativo_duplicato of string
  | Consegna_senza_righe
  | Overflow of string

(** Mantiene l'ordine delle righe; ordina i riepiloghi per aliquota crescente.
    I pareggi nella consegna sono risolti con [String.compare] sugli ID.
    Restituisce [Overflow] se un importo o un prodotto intermedio non è
    rappresentabile come int64 non negativo. *)
val calcola : richiesta -> (preventivo, errore) result
