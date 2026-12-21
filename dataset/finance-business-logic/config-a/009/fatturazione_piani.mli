(** Tutti gli importi sono in centesimi e le aliquote in punti base.
    Gli importi e tutti i prodotti e le somme intermedi devono essere
    rappresentabili come int64. Prezzi e aliquote IVA sono non negativi. *)

type piano = {
  id_piano : string;
  prezzo_mensile : int64;
  aliquota_iva : int64;
}

type variazione = {
  giorno : int;
  nuovo_piano : string option;
}

type abbonamento = {
  id_abbonamento : string;
  piano_iniziale : string option;
  sconto : int64;
  variazioni : variazione list;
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
  importo_da_pagare : int64;
}

(** [fattura_periodo ~giorni_periodo ~catalogo abbonamenti] produce una
    fattura per abbonamento, ordinata per identificativo. Gli identificativi
    di piano e abbonamento devono essere univoci. Solleva [Invalid_argument]
    per input non validi o overflow di un calcolo intermedio. *)
val fattura_periodo :
  giorni_periodo:int -> catalogo:piano list -> abbonamento list -> fattura list
