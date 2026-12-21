(** Fatturazione di un singolo periodo commerciale. Tutti gli importi sono
    espressi in centesimi e le aliquote in punti base. *)

type piano = {
  id_piano : string;
  prezzo_mensile : int64;
  iva_bp : int;
}

type abbonamento = {
  id_abbonamento : string;
  piano_iniziale : string option;
  sconto_bp : int;
}

type variazione = {
  id_abbonamento : string;
  giorno : int;
  nuovo_piano : string option;
}

type riga = {
  id_piano : string;
  primo_giorno : int;
  ultimo_giorno : int;
  giorni : int;
  imponibile : int64;
  iva : int64;
  totale : int64;
}

type fattura = {
  id_abbonamento : string;
  righe : riga list;
  totale_imponibile : int64;
  totale_iva : int64;
  importo_da_pagare : int64;
}

(** [fattura_periodo ~giorni_periodo ~catalogo ~abbonamenti ~variazioni]
    restituisce una fattura per abbonamento, ordinata per identificativo.
    Gli identificativi di piani e abbonamenti devono essere univoci; ogni
    variazione deve riferirsi a un abbonamento esistente. Prezzi e aliquote
    IVA devono essere non negativi. Gli sconti devono essere fra 0 e 10000.
    Solleva [Invalid_argument] per input non validi o se un prodotto o una
    somma necessari non sono rappresentabili come int64 non negativo. *)
val fattura_periodo :
  giorni_periodo:int ->
  catalogo:piano list ->
  abbonamenti:abbonamento list ->
  variazioni:variazione list ->
  fattura list
