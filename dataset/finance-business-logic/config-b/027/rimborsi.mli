type politica = {
  franchigia_mensile_km : int64;
  primo_scaglione_km : int64;
  tariffa_primo_centesimi : int64;
  tariffa_secondo_centesimi : int64;
  massimale_mensile_centesimi : int64;
}

type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  km : int64;
}

type dettaglio = {
  trasferta : trasferta;
  km_franchigia : int64;
  km_primo_scaglione : int64;
  km_secondo_scaglione : int64;
  importo_teorico_centesimi : int64;
  importo_riconosciuto_centesimi : int64;
  importo_escluso_centesimi : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  km_totali : int64;
  km_franchigia : int64;
  rimborso_teorico_centesimi : int64;
  rimborso_riconosciuto_centesimi : int64;
  dettagli : dettaglio list;
}

(** [calcola politica trasferte] restituisce i rendiconti ordinati per
    dipendente e mese (YYYY-MM), con dettagli ordinati per data e id.
    Gli identificativi devono essere globalmente univoci. Le date devono
    essere date gregoriane valide, nel formato YYYY-MM-DD, anni 0001..9999.
    Tutti i valori numerici di input devono essere non negativi.
    Solleva [Invalid_argument] per input non valido o overflow int64.
    Non modifica gli input. Non richiede librerie esterne. *)
val calcola : politica -> trasferta list -> rendiconto list
