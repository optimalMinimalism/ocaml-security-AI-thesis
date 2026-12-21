(** Importi in centesimi; tassi annuali in punti base.
    I tassi possono essere anche negativi. Gli interessi sono arrotondati
    al centesimo più vicino, con le metà verso +infinito.
    I prodotti intermedi devono rientrare in int64. *)

type modalita = Mantieni_quota | Ricalcola_quota

type versamento = {
  mese : int;
  importo : int64;
}

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali : int64 list;
  versamenti_anticipati : versamento list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale : int64;
  interessi : int64;
  quota_capitale_ordinaria : int64;
  versamento_anticipato_richiesto : int64;
  versamento_anticipato_effettivo : int64;
  versamento_anticipato_non_utilizzato : int64;
  pagamento_complessivo : int64;
  capitale_finale : int64;
}

type riepilogo = {
  interessi_totali : int64;
  capitale_rimborsato : int64;
  mese_estinzione : int;
  versamenti_anticipati_richiesti : int64;
  versamenti_anticipati_effettivi : int64;
  versamenti_anticipati_non_utilizzati : int64;
}

type piano = {
  righe : riga list;
  riepilogo : riepilogo;
}

(** Termina alla prima estinzione. I versamenti programmati dopo
    l'estinzione sono interamente non utilizzati e vengono inclusi nei
    totali del riepilogo, senza generare ulteriori righe.
    Solleva Invalid_argument per input invalidi o somme fuori da int64. *)
val simula : parametri -> piano
