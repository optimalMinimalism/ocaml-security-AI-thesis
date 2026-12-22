(** Calcolo dei rimborsi mensili con soli interi a 64 bit. *)

type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  km : int64;
}

type politica = {
  franchigia_mensile_km : int64;
  primo_scaglione_km : int64;
  tariffa_primo_centesimi : int64;
  tariffa_secondo_centesimi : int64;
  massimale_mensile_centesimi : int64;
}

type dettaglio = {
  trasferta : trasferta;
  km_franchigia : int64;
  km_primo_scaglione : int64;
  km_secondo_scaglione : int64;
  importo_teorico : int64;
  importo_riconosciuto : int64;
  escluso_dal_massimale : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  km_totali : int64;
  km_franchigia : int64;
  rimborso_teorico : int64;
  rimborso_riconosciuto : int64;
  dettagli : dettaglio list;
}

exception Overflow of string

(** [calcola politica trasferte] restituisce i rendiconti ordinati per
    dipendente e mese (confronto lessicografico). I dettagli sono ordinati
    per data e poi per identificativo, entrambi lessicograficamente.

    Ogni gruppo dipendente-mese ha franchigia, scaglioni e massimale propri.
    Gli importi sono espressi in centesimi e le distanze in chilometri.
    Sono prodotti anche i gruppi contenenti soltanto trasferte da zero km;
    una lista vuota produce una lista vuota.

    Solleva [Invalid_argument] per valori negativi, identificativi duplicati
    nell'intero input o date non valide. Le date devono essere esattamente
    YYYY-MM-DD, nel calendario gregoriano, con anno da 0001 a 9999.
    Solleva [Overflow] se un prodotto o totale richiesto non è rappresentabile
    come [int64], anche se il massimale limiterebbe l'importo riconosciuto.
    La politica viene validata anche quando l'elenco delle trasferte è vuoto. *)
val calcola : politica -> trasferta list -> rendiconto list
