(** Calcolo puro di piani di ammortamento. Importi in centesimi di euro. *)

type mese = { anno : int; numero : int }

(** Ordinamento cronologico. I mesi validi hanno anno >= 1 e numero 1..12. *)
val confronta_mesi : mese -> mese -> int

module Mesi : Set.S with type elt = mese

type cespite = {
  identificativo : string;
  costo : int64;
  valore_residuo : int64;
  mese_iniziale : mese;
  durata_mesi : int;
  mesi_inattivi : Mesi.t;
  dismissione : mese option;
}

type riga_mensile = {
  mese : mese;
  quota : int64;
  ammortamento_cumulato : int64;
  valore_contabile : int64;
}

type piano = {
  identificativo : string;
  calendario : riga_mensile list;
  valore_alla_dismissione : int64 option;
}

type dettaglio_mensile = {
  identificativo : string;
  dettaglio : riga_mensile;
}

type riga_annuale_cespite = {
  identificativo : string;
  quota_annua : int64;
  valore_contabile_fine_anno : int64;
}

type riepilogo_annuale = {
  anno : int;
  cespiti : riga_annuale_cespite list;
  quota_totale : int64;
  valore_contabile_totale : int64;
}

type esito = {
  piani : piano list;
  dettaglio_mensile : dettaglio_mensile list;
  riepiloghi_annuali : riepilogo_annuale list;
}

type errore =
  | Dati_non_validi of string
  | Overflow_importi
  | Limite_calendario

type risultato = (esito, errore) result

(** Non modifica gli input.

    Richiede identificativi univoci, importi non negativi, residuo <= costo,
    durata positiva e mesi validi, inclusi quelli inattivi. La dismissione
    non puo precedere il mese iniziale. I mesi inattivi fuori piano sono ignorati.

    I piani sono ordinati per mese iniziale e identificativo; ogni calendario
    e cronologico. Il dettaglio globale e ordinato per mese e identificativo.
    I riepiloghi sono ordinati per anno e, al loro interno, per identificativo.

    L'intervallo annuale va dal primo anno iniziale all'ultimo anno di calendario
    o dismissione, estremi inclusi. Prima dell'inizio il valore e zero; dopo il
    completamento resta il residuo, salvo dismissione. Dall'anno di dismissione
    il valore di fine anno e zero, anche nel dettaglio annuale del cespite.
    Il valore alla dismissione resta disponibile separatamente nel piano.

    Lista vuota: risultato con tutte le liste vuote. Gli overflow dei totali
    monetari e l'esaurimento degli anni rappresentabili sono errori espliciti.
*)
val calcola : cespite list -> risultato
