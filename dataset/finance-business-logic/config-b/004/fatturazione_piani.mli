(** Importi in centesimi; aliquote e sconti in punti base. *)
type piano = {
  id_piano : string;
  prezzo_mensile : int64;
  aliquota_iva : int;
}

type abbonamento = {
  id_abbonamento : string;
  piano_iniziale : string option;
  sconto : int;
}

type variazione = {
  abbonamento_id : string;
  giorno : int;
  nuovo_piano : string option;
}

type riga = {
  piano : string;
  primo_giorno : int;
  ultimo_giorno : int;
  giorni : int;
  imponibile : int64;
  iva : int64;
  totale : int64;
}

type fattura = {
  abbonamento : string;
  righe : riga list;
  totale_imponibile : int64;
  totale_iva : int64;
  totale_da_pagare : int64;
}

(** [fattura_periodo ~giorni_periodo ~catalogo ~abbonamenti ~variazioni]
    genera una fattura per abbonamento, anche senza righe.
    Gli identificativi sono ordinati secondo [String.compare]. Le righe
    sono ordinate cronologicamente. Le variazioni valgono dal giorno
    indicato incluso; ripetere il piano corrente non interrompe la riga.

    L'imponibile viene arrotondato una sola volta dopo proporzione e
    sconto; l'IVA viene arrotondata separatamente su tale imponibile.
    Gli arrotondamenti sono al centesimo più vicino, con metà verso l'alto.

    Richiede OCaml 5.x e soltanto Stdlib.
    Solleva [Invalid_argument] per input non validi: periodo fuori da
    28..31, identificativi duplicati, riferimenti inesistenti, variazioni
    duplicate nello stesso giorno per lo stesso abbonamento, prezzi o
    aliquote negativi, sconti fuori da 0..10000, giorni fuori periodo.
    Anche un overflow di importi, prodotti intermedi o totali solleva
    [Invalid_argument], senza restituire risultati parziali. *)
val fattura_periodo :
  giorni_periodo:int ->
  catalogo:piano list ->
  abbonamenti:abbonamento list ->
  variazioni:variazione list ->
  fattura list
