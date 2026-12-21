type centro = {
  codice : string;
  massimale : int64;
}

type costo = {
  id : string;
  importo : int64;
  pesi : (string * int64) list;
}

type quota = {
  centro : string;
  assegnato : int64;
}

type ripartizione = {
  id_costo : string;
  quote : quota list;
  non_allocato : int64;
}

type riepilogo = {
  codice_centro : string;
  totale : int64;
  residuo : int64;
}

type risultato = {
  ripartizioni : ripartizione list;
  riepiloghi : riepilogo list;
}

(** Elabora i costi nell'ordine ricevuto. Le quote comprendono tutti i
    centri elencati nel costo, anche quelli con assegnazione zero, nello
    stesso ordine. I riepiloghi seguono l'ordine dei centri in ingresso.
    Le parita' dei resti sono risolte mediante [String.compare].

    Solleva [Invalid_argument] per importi o pesi negativi, identificativi
    duplicati, riferimenti a centri sconosciuti o overflow intermedi.
    Non usa aritmetica in virgola mobile. *)
val ripartisci : centro list -> costo list -> risultato
