(** Liquidazione mensile delle provvigioni. Tutti gli importi sono in centesimi. *)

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
  identificativo_venditore : string;
  fatturato_netto : int64;
  contributi : contributo list;
  premio_maturato : int64;
  riduzione_tetto : int64;
  provvigione_finale : int64;
}

(** [calcola ~mese ~movimenti ~scaglioni ~venditori] restituisce un prospetto
    per ogni venditore, ordinato per identificativo. I contributi sono nello
    stesso ordine degli scaglioni, anche quando la base imponibile è zero.

    Il mese deve avere formato YYYY-MM con mese fra 01 e 12. Gli identificativi
    devono essere univoci e ogni movimento deve riferirsi a un venditore
    configurato. Gli importi dei movimenti devono essere positivi; gli altri
    importi e le aliquote devono essere non negativi. Gli scaglioni devono
    essere non vuoti, con limiti finiti positivi e strettamente crescenti,
    seguiti da un unico scaglione illimitato.

    Solleva [Invalid_argument] se un input non rispetta queste condizioni.
    Si assume che tutti i risultati intermedi siano rappresentabili in int64. *)
val calcola :
  mese:string ->
  movimenti:movimento list ->
  scaglioni:scaglione list ->
  venditori:venditore list ->
  prospetto list
