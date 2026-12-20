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

(** Importi in centesimi; aliquote in punti base (10000 = 100%).
    Restituisce tutti i venditori in ordine String.compare, includendo
    un contributo per ogni scaglione, anche con base zero.
    Il premio maturato e' riportato prima dell'applicazione del tetto.

    Richiede risultati intermedi rappresentabili in int64.
    Solleva Invalid_argument per mese di riferimento non valido,
    configurazioni non valide, identificativi duplicati o movimenti
    del mese con importo non positivo o venditore sconosciuto.
    I movimenti degli altri mesi sono ignorati completamente. *)
val calcola :
  mese:string ->
  movimenti:movimento list ->
  scaglioni:scaglione list ->
  venditori:venditore list ->
  prospetto list
