type tipo_movimento = Vendita | Reso

type movimento = {
  mese : string;
  venditore : string;
  tipo : tipo_movimento;
  importo : int64;
}

type scaglione = {
  limite_superiore : int64 option;
  aliquota_punti_base : int64;
}

type venditore = {
  identificativo : string;
  soglia_premio : int64;
  premio_fisso : int64;
  tetto_mensile : int64 option;
}

type contributo = {
  base_imponibile : int64;
  provvigione : int64;
}

type prospetto = {
  identificativo : string;
  fatturato_netto : int64;
  contributi : contributo list;
  premio_maturato : int64;
  riduzione_tetto : int64;
  provvigione_finale : int64;
}

(** [calcola mese movimenti scaglioni venditori] restituisce un prospetto per
    ogni venditore, ordinato per identificativo. I contributi sono nello stesso
    ordine degli scaglioni. Solleva [Invalid_argument] per dati non validi:
    mesi non conformi a YYYY-MM, importi non positivi, venditori duplicati o
    sconosciuti, parametri negativi, oppure scaglioni vuoti o non crescenti,
    senza un unico scaglione illimitato finale. Gli importi e i risultati
    intermedi devono essere rappresentabili come [int64]. *)
val calcola : string -> movimento list -> scaglione list -> venditore list -> prospetto list
