type giorno = int
type importo = int64

type intervallo = { inizio : giorno; fine : giorno }

type conto = {
  id_conto : string;
  saldo_apertura : importo;
  soglia_minima : importo;
}

type direzione = Entrata | Uscita

type calendario =
  | Singolo of giorno
  | Ricorrente of { primo : giorno; ultimo : giorno; passo : int }

type flusso = {
  id_flusso : string;
  conto : string;
  direzione : direzione;
  importo : importo;
  calendario : calendario;
}

type trasferimento = {
  id_trasferimento : string;
  giorno : giorno;
  origine : string;
  destinazione : string;
  importo : importo;
}

type riga = {
  giorno : giorno;
  conto : string;
  saldo_iniziale : importo;
  entrate : importo;
  uscite : importo;
  saldo_finale : importo;
}

type consolidato = { giorno : giorno; saldo : importo }

type segnalazione = {
  giorno : giorno;
  conto : string;
  saldo_finale : importo;
  soglia_minima : importo;
}

type risultato = {
  prospetto : riga list;
  consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

(** Importi in centesimi. Prospetto e segnalazioni ordinati per giorno e
    identificativo del conto (String.compare); consolidati per giorno.
    Gli eventi precedenti all'intervallo non modificano i saldi di apertura.
    Tutte le somme intermedie devono essere rappresentabili in int64.
    Solleva Invalid_argument per intervalli, riferimenti, identificativi
    duplicati o altri dati non validi. Gli identificativi dei flussi e dei
    trasferimenti hanno spazi dei nomi separati. *)
val prevedi :
  intervallo:intervallo ->
  conti:conto list ->
  flussi:flusso list ->
  trasferimenti:trasferimento list ->
  risultato
