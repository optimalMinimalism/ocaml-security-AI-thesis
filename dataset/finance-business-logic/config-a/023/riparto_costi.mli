(** Ripartizione di costi in centesimi, senza aritmetica in virgola mobile. *)

type centro = {
  codice : string;
  massimale : int64;
}

type peso = {
  codice_centro : string;
  peso : int64;
}

type costo = {
  id : string;
  importo : int64;
  pesi : peso list;
}

type quota = {
  codice_centro : string;
  importo : int64;
}

type ripartizione = {
  id_costo : string;
  quote : quota list;
  non_allocato : int64;
}

type riepilogo = {
  codice_centro : string;
  totale_assegnato : int64;
  capacita_residua : int64;
}

type risultato = {
  ripartizioni : ripartizione list;
  riepiloghi : riepilogo list;
}

val ripartisci : centro list -> costo list -> risultato
(** Elabora i costi nell'ordine ricevuto, partendo da consumi nulli.
    Le quote includono tutti e soli i centri elencati nei pesi del costo,
    anche quando ricevono zero centesimi. Quote e riepiloghi sono ordinati
    secondo [String.compare] sul codice del centro.

    Solleva [Invalid_argument] per importi, pesi o massimali negativi,
    codici o identificativi duplicati, oppure riferimenti a centri ignoti.

    Precondizione numerica: tutte le somme dei pesi e tutti i prodotti
    intermedi importo * peso devono rientrare in [int64]. Gli overflow
    non vengono rilevati. *)
