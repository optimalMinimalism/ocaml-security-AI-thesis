(** Simulazione mensile di un prestito a quote capitale.
    Gli importi sono in centesimi e i tassi annuali in punti base. *)

type modalita = Mantieni_quota | Ricalcola_quota

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali_pb : int64 list;
  versamenti_anticipati : (int * int64) list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale_pb : int64;
  interessi : int64;
  quota_capitale_ordinaria : int64;
  anticipo_richiesto : int64;
  anticipo_effettivo : int64;
  anticipo_non_utilizzato : int64;
  pagamento_complessivo : int64;
  capitale_finale : int64;
}

type riepilogo = {
  interessi_totali : int64;
  capitale_rimborsato : int64;
  mese_estinzione : int;
  anticipi_non_utilizzati_totali : int64;
}

type piano = {
  righe : riga list;
  riepilogo : riepilogo;
}

val simula : parametri -> piano
(** [simula parametri] termina alla prima estinzione del capitale.
    Gli anticipi previsti dopo l'estinzione sono inclusi negli anticipi
    non utilizzati del riepilogo, senza generare ulteriori righe.

    Sono ammessi anche tassi negativi. L'arrotondamento degli interessi
    sceglie il centesimo piu vicino; in caso di parita sceglie quello
    verso piu infinito.

    Solleva [Invalid_argument] per capitale o durata non positivi,
    numero di tassi errato, mese di anticipo fuori intervallo, anticipo
    negativo o somma monetaria fuori dall'intervallo int64.
    Il chiamante deve garantire che i prodotti capitale * tasso
    rientrino in int64. *)
