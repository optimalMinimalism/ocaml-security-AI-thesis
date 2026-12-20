(** Importi espressi in centesimi. Sono richieste somme rappresentabili in int64. *)
type direzione = Entrata | Uscita

type calendario =
  | Singolo of int
  | Ricorrente of { primo : int; ultimo : int; passo : int }

type intervallo = { inizio : int; fine : int }

type conto = {
  id_conto : string;
  saldo_iniziale : int64;
  soglia_minima : int64;
}

type flusso = {
  id_flusso : string;
  conto : string;
  direzione : direzione;
  importo : int64;
  calendario : calendario;
}

type trasferimento = {
  id_trasferimento : string;
  giorno : int;
  origine : string;
  destinazione : string;
  importo : int64;
}

type riga = {
  giorno : int;
  conto : string;
  saldo_iniziale : int64;
  entrate : int64;
  uscite : int64;
  saldo_finale : int64;
}

type consolidato = { giorno : int; saldo : int64 }

type segnalazione = {
  giorno : int;
  conto : string;
  saldo_finale : int64;
  soglia_minima : int64;
}

type risultato = {
  prospetto : riga list;
  consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

(** [prevedi] include ogni giorno dell'intervallo e ogni conto.
    Prospetto e segnalazioni sono ordinati per giorno e identificativo
    del conto (String.compare); i consolidati per giorno.
    Il saldo iniziale fornito riguarda l'apertura di [intervallo.inizio]:
    gli eventi precedenti sono ignorati.
    Le soglie sono verificate sul saldo finale con confronto stretto.
    Solleva [Invalid_argument] per intervalli o calendari non validi,
    conti duplicati o sconosciuti, importi non positivi e trasferimenti
    verso lo stesso conto. Gli identificativi degli eventi sono metadati:
    ogni elemento della lista viene contabilizzato una volta per occorrenza. *)
val prevedi :
  intervallo:intervallo ->
  conti:conto list ->
  flussi:flusso list ->
  trasferimenti:trasferimento list ->
  risultato
