(** Importi in centesimi di euro. Non sono necessarie librerie esterne. *)

type mese = { anno : int; numero : int }

type cespite = {
  id : string;
  costo : int64;
  valore_residuo : int64;
  inizio : mese;
  durata_mesi : int;
  mesi_inattivi : mese list;
  dismissione : mese option;
}

type riga_mensile = {
  mese : mese;
  quota : int64;
  cumulato : int64;
  valore_contabile : int64;
}

type piano = {
  cespite_id : string;
  calendario : riga_mensile list;
  valore_alla_dismissione : int64 option;
}

type valore_annuale = {
  cespite_id : string;
  quota_annua : int64;
  valore_fine_anno : int64;
}

type riepilogo_annuale = {
  anno : int;
  dettagli : valore_annuale list;
  totale_quote : int64;
  totale_valore_contabile : int64;
}

type risultato = {
  piani : piano list;
  riepiloghi : riepilogo_annuale list;
}

(** [calcola cespiti] non modifica i dati ricevuti. I piani e i dettagli
    annuali sono ordinati per identificativo; le righe mensili e i riepiloghi
    sono ordinati cronologicamente. I riepiloghi coprono tutti gli anni dal
    primo inizio all'ultimo completamento o dismissione. Un cespite non ancora
    iniziato o già dismesso ha valore di fine anno zero. Una dismissione
    successiva al completamento mantiene il valore residuo fino all'anno
    precedente alla dismissione. Una lista vuota produce risultati vuoti.

    Restituisce [Error] per dati non validi, identificativi duplicati o
    overflow degli importi o dell'anno. Gli anni possono essere interi
    qualsiasi, purché il calendario sia rappresentabile. *)
val calcola : cespite list -> (risultato, string) result
