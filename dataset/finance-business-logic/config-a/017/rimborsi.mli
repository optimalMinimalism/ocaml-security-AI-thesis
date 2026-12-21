(** Tutti i chilometri e gli importi sono rappresentati con [int64]. *)
type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  chilometri : int64;
}

type politica = {
  franchigia : int64;
  primo_scaglione : int64;
  tariffa_primo : int64;
  tariffa_secondo : int64;
  massimale : int64;
}

type dettaglio = {
  trasferta : trasferta;
  km_franchigia : int64;
  km_primo_scaglione : int64;
  km_secondo_scaglione : int64;
  teorico : int64;
  riconosciuto : int64;
  escluso : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  km_totali : int64;
  km_franchigia : int64;
  teorico : int64;
  riconosciuto : int64;
  dettagli : dettaglio list;
}

(** [calcola politica trasferte] restituisce i rendiconti ordinati per
    dipendente e mese, con dettagli ordinati per data e identificativo.
    Solleva [Invalid_argument] per valori negativi, date ISO non valide,
    identificativi duplicati o risultati non rappresentabili in [int64]. *)
val calcola : politica -> trasferta list -> rendiconto list
