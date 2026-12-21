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
  codice_centro : string;
  assegnato : int64;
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

(** Elabora i costi nell'ordine indicato. Le quote sono ordinate per codice e
    includono solo importi positivi; i riepiloghi seguono l'ordine dei centri.
    Solleva [Invalid_argument] per identificativi duplicati, riferimenti a
    centri inesistenti o valori negativi. I calcoli intermedi devono rientrare
    in [int64]. *)
val ripartisci : centro list -> costo list -> risultato
