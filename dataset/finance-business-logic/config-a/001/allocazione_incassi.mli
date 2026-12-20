type fattura = {
  id_fattura : string;
  cliente : string;
  scadenza : int;
  residuo : int64;
}

type incasso = {
  id_incasso : string;
  cliente : string;
  importo : int64;
}

type credito_cliente = {
  cliente : string;
  credito : int64;
}

type sorgente =
  | Credito_iniziale
  | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  cliente : string;
  id_fattura : string;
  importo_applicato : int64;
}

type totale_cliente = {
  cliente : string;
  totale_applicato : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti_finali : credito_cliente list;
  totali_applicati : totale_cliente list;
}

(** Applica prima i crediti iniziali, in ordine lessicografico di cliente,
    poi gli incassi nell'ordine ricevuto. Le fatture di ciascun cliente
    sono considerate per scadenza e poi per identificativo.

    Conserva anche le fatture estinte, con residuo zero. I riepiloghi
    includono tutti i clienti presenti negli input, anche con valori zero.
    String.compare determina tutti gli ordinamenti testuali.

    Solleva Invalid_argument per identificativi di fattura o incasso
    duplicati, clienti duplicati nei crediti iniziali, importi non positivi
    di fatture/incassi o crediti iniziali negativi.
    Si assume che tutte le somme siano rappresentabili come int64. *)
val esegui :
  fatture:fattura list ->
  incassi:incasso list ->
  crediti_iniziali:credito_cliente list ->
  risultato
