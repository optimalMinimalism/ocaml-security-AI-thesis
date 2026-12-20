type tipo_movimento = Vendita | Reso

type movimento = {
  mese : string;
  venditore : string;
  tipo : tipo_movimento;
  importo : int64;
}

type scaglione = {
  limite_superiore : int64 option;
  aliquota_pb : int64;
}

type venditore = {
  identificativo : string;
  soglia_premio : int64;
  premio_fisso : int64;
  tetto_mensile : int64 option;
}

type contributo_scaglione = {
  scaglione : scaglione;
  base_imponibile : int64;
  provvigione : int64;
}

type prospetto = {
  identificativo : string;
  fatturato_netto : int64;
  contributi : contributo_scaglione list;
  premio_maturato : int64;
  riduzione_tetto : int64;
  provvigione_finale : int64;
}

(** Importi in centesimi e aliquote in punti base.
    Gli scaglioni devono essere non vuoti, con limiti finiti strettamente
    crescenti e positivi, seguiti da un unico scaglione illimitato.
    Le aliquote e i parametri monetari dei venditori devono essere non negativi.
    Gli identificativi dei venditori devono essere univoci.

    Ogni prospetto contiene tutti gli scaglioni, anche quelli con base zero.
    Il premio maturato e i contributi sono riportati prima del tetto.
    L'ordinamento dei prospetti usa String.compare.

    Solleva Invalid_argument per configurazioni non valide, mese richiesto
    non valido o movimenti del mese richiesto non validi. I movimenti degli
    altri mesi vengono ignorati interamente.
    Si assumono rappresentabili tutti i risultati intermedi int64. *)
val calcola :
  mese:string ->
  movimenti:movimento list ->
  scaglioni:scaglione list ->
  venditori:venditore list ->
  prospetto list
