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

type sorgente =
  | Credito_iniziale of string
  | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  id_fattura : string;
  cliente : string;
  importo : int64;
}

type totale_applicato = {
  cliente : string;
  importo : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti_finali : credito list;
  totali_applicati : totale_applicato list;
}

(** Applica prima i crediti iniziali, ordinati per cliente, quindi gli
    incassi nell'ordine ricevuto. Le fatture di ciascun cliente sono
    elaborate per scadenza e poi per identificativo, con confronto String.compare.

    Conserva tutte le fatture, comprese quelle saldate. I riepiloghi includono
    tutti i clienti presenti negli input, anche con importi finali nulli.
    Le assegnazioni hanno importo positivo e mantengono l'ordine di produzione.
    [Credito_iniziale cliente] identifica un impiego del credito iniziale.

    Solleva [Invalid_argument] per identificativi di fattura o incasso duplicati,
    clienti duplicati nella lista dei crediti, residui/importi degli incassi
    non positivi o crediti negativi. Gli identificativi di fattura e incasso
    appartengono a spazi distinti. Si assumono somme rappresentabili in int64.
    Non modifica gli input. *)
val esegui :
  fatture:fattura list ->
  incassi:incasso list ->
  crediti_iniziali:credito list ->
  risultato
