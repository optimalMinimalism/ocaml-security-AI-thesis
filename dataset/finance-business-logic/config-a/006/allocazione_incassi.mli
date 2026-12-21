type fattura = {
  id : string;
  cliente : string;
  scadenza : int;
  residuo : int64;
}

type incasso = {
  id_incasso : string;
  cliente_incasso : string;
  importo : int64;
}

type credito = {
  cliente_credito : string;
  importo_credito : int64;
}

type sorgente = Credito_iniziale | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  id_fattura : string;
  importo_applicato : int64;
}

type totale_cliente = {
  cliente_totale : string;
  totale_applicato : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti : credito list;
  totali : totale_cliente list;
}

(** Applica prima i crediti iniziali, in ordine crescente di cliente, poi gli
    incassi nell'ordine fornito. Crediti e totali includono tutti i clienti
    presenti nell'input, anche con importo zero. Solleva Invalid_argument per
    identificativi duplicati, clienti duplicati nei crediti o importi invalidi. *)
val esegui : fattura list -> incasso list -> credito list -> risultato
