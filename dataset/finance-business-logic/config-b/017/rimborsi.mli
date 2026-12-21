(** Calcolo dei rimborsi chilometrici mensili. Tutte le distanze sono
    espresse in chilometri e tutti gli importi in centesimi. *)

type trasferta = {
  id : string;
  dipendente : string;
  data : string;
  chilometri : int64;
}

type politica = {
  franchigia_mensile : int64;
  ampiezza_primo_scaglione : int64;
  tariffa_primo_scaglione : int64;
  tariffa_secondo_scaglione : int64;
  massimale_mensile : int64;
}

type dettaglio = {
  trasferta : trasferta;
  chilometri_in_franchigia : int64;
  chilometri_primo_scaglione : int64;
  chilometri_secondo_scaglione : int64;
  importo_teorico : int64;
  importo_riconosciuto : int64;
  importo_escluso : int64;
}

type rendiconto = {
  dipendente : string;
  mese : string;
  chilometri_totali : int64;
  chilometri_in_franchigia : int64;
  rimborso_teorico : int64;
  rimborso_riconosciuto : int64;
  dettagli : dettaglio list;
}

(** [calcola politica trasferte] restituisce i rendiconti ordinati per
    dipendente e mese. I dettagli sono ordinati per data e identificativo.

    Solleva [Invalid_argument] per valori negativi, date non valide,
    identificativi duplicati o risultati non rappresentabili in [int64].
    Le date accettate sono gregoriane nel formato YYYY-MM-DD, con anno
    compreso tra 0001 e 9999. *)
val calcola : politica -> trasferta list -> rendiconto list
