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

type credito = {
  cliente : string;
  importo : int64;
}

type sorgente = Credito_iniziale | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  id_fattura : string;
  cliente : string;
  importo : int64;
}

type totale_cliente = {
  cliente : string;
  applicato : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti : credito list;
  totali_applicati : totale_cliente list;
}

(** [esegui fatture incassi crediti_iniziali] applica prima i crediti
    iniziali, in ordine crescente di cliente, quindi gli incassi nell'ordine
    fornito. Per ogni cliente le fatture sono visitate per scadenza e poi
    identificativo crescenti. Le assegnazioni conservano l'ordine di produzione;
    le fatture risultanti sono ordinate per identificativo e i riepiloghi per
    cliente. Crediti e totali includono tutti i clienti presenti nell'input,
    anche quando il rispettivo importo è zero.

    Solleva [Invalid_argument] per identificativi di fattura o incasso
    duplicati, clienti duplicati nei crediti iniziali, residui o incassi non
    positivi, oppure crediti iniziali negativi. Le somme devono essere
    rappresentabili come [int64]. *)
val esegui : fattura list -> incasso list -> credito list -> risultato
