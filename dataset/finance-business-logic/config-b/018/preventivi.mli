(** Importi in centesimi; sconti e aliquote in punti base. *)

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
  id : string;
  aliquota : int;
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
  imponibile_totale : int64;
  imposta_totale : int64;
  totale_generale : int64;
}

type errore =
  | Input_non_valido of string
  | Identificativo_duplicato of string
  | Consegna_senza_righe
  | Overflow

(** Restituisce [Overflow] se un importo o prodotto intermedio non entra
    in int64. Le righe mantengono l'ordine di input; i riepiloghi sono
    ordinati per aliquota crescente. *)
val calcola : richiesta -> (preventivo, errore) result
