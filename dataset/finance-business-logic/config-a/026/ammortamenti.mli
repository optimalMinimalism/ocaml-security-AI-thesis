(** Importi espressi in centesimi di euro. Nessuna funzione modifica gli input. *)

type mese = { anno : int; numero : int }

type cespite = {
  identificativo : string;
  costo : int64;
  valore_residuo : int64;
  mese_iniziale : mese;
  durata_mesi : int;
  mesi_inattivi : mese list;
  dismissione : mese option;
}

type riga_mensile = {
  identificativo : string;
  mese : mese;
  quota : int64;
  ammortamento_cumulato : int64;
  valore_contabile : int64;
}

type piano = {
  cespite : cespite;
  calendario : riga_mensile list;
  valore_finale : int64;
  valore_alla_dismissione : int64 option;
}

type riepilogo_cespite = {
  identificativo : string;
  quota_annua : int64;
  (** [None] prima dell'entrata in servizio e dall'anno di dismissione.
      Dopo il completamento, in assenza di dismissione, resta il residuo. *)
  valore_contabile_fine_anno : int64 option;
}

type riepilogo_annuale = {
  anno : int;
  cespiti : riepilogo_cespite list;
  ammortamento_totale : int64;
  valore_contabile_totale : int64;
}

type risultato = {
  piani : piano list;
  dettaglio_mensile : riga_mensile list;
  riepiloghi : riepilogo_annuale list;
}

type errore =
  | Dati_non_validi of string
  | Overflow_importi
  | Limite_calendario

(** Confronto cronologico. *)
val confronta_mesi : mese -> mese -> int

(** Valida tutti gli input e restituisce un errore esplicito in caso di
    dati non validi, overflow dei totali o anno non rappresentabile.
    Gli anni sono interi; il numero del mese deve essere tra 1 e 12.
    La dismissione non puo' precedere il mese iniziale.
    I mesi inattivi duplicati sono considerati una sola volta.

    I piani sono ordinati per identificativo; il dettaglio globale per
    mese e identificativo. I riepiloghi coprono ogni anno dal primo
    inizio all'ultimo completamento o dismissione dichiarata, inclusi.
    Una lista vuota produce tre liste vuote. *)
val calcola : cespite list -> (risultato, errore) result
