type modalita = Mantieni_quota | Ricalcola_quota

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali_bp : int list;
  versamenti_anticipati : (int * int64) list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale_bp : int;
  interessi : int64;
  quota_capitale : int64;
  versamento_anticipato : int64;
  versamento_non_utilizzato : int64;
  pagamento_totale : int64;
  capitale_finale : int64;
}

type riepilogo = {
  interessi_totali : int64;
  capitale_rimborsato : int64;
  mese_estinzione : int;
  versamenti_non_utilizzati : int64;
}

type piano = { righe : riga list; riepilogo : riepilogo }

(** Solleva [Invalid_argument] per input non validi o risultati fuori int64.
    I versamenti programmati dopo l'estinzione sono inclusi nel totale non
    utilizzato del riepilogo; non vengono generate righe dopo l'estinzione. *)
val simula : parametri -> piano
