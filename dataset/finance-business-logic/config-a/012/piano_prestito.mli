type modalita = Mantieni_quota | Ricalcola_quota

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali : int64 list;
  versamenti_anticipati : (int * int64) list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale : int64;
  interessi : int64;
  quota_capitale : int64;
  versamento_effettivo : int64;
  versamento_non_utilizzato : int64;
  pagamento_complessivo : int64;
  capitale_finale : int64;
}

type riepilogo = {
  interessi_totali : int64;
  capitale_rimborsato : int64;
  mese_estinzione : int;
  versamenti_non_utilizzati : int64;
}

type piano = { righe : riga list; riepilogo : riepilogo }

(** Importi in centesimi e tassi annuali in punti base. Solleva
    [Invalid_argument] per input non validi o somme fuori da int64.
    I prodotti capitale per tasso devono rientrare in int64. I versamenti
    previsti dopo l'estinzione sono inclusi nel totale non utilizzato. *)
val simula : parametri -> piano
