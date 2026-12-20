(** Fatturazione mensile proporzionale. Dipendenze: soltanto Stdlib. *)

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
  abbonamento : string;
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
  imponibile : int64;
  iva : int64;
  totale : int64;
}

val fattura_periodo :
  giorni_periodo:int ->
  catalogo:piano list ->
  abbonamenti:abbonamento list ->
  variazioni:variazione list ->
  fattura list
(** Le variazioni decorrono dal giorno indicato incluso. Le fatture sono
    ordinate secondo [String.compare] sull'identificativo; le righe per giorno
    iniziale. I periodi sospesi non producono righe. Le righe di piani attivi
    sono mantenute anche quando il loro importo arrotondato è zero.

    L'imponibile è arrotondato una sola volta dopo proporzione e sconto;
    l'IVA è arrotondata separatamente sull'imponibile già arrotondato.
    Gli arrotondamenti sono al centesimo più vicino, con metà verso l'alto.

    Solleva [Invalid_argument] per giorni, prezzi, aliquote o sconti non validi,
    identificativi duplicati, riferimenti inesistenti, variazioni duplicate
    nello stesso giorno o overflow di prodotti e somme int64.
    Le aliquote IVA devono essere non negative; gli sconti in [0, 10000]. *)
