(** Importi in centesimi. Gli identificativi dei conti devono essere univoci;
    tutti i conti citati dagli eventi devono esistere. *)
type conto = {
  id_conto : string;
  saldo_apertura : int64;
  soglia_minima : int64;
}

type direzione = Entrata | Uscita

type calendario =
  | Giorno_singolo of int
  | Ricorrente of { primo : int; ultimo : int; passo : int }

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
  id_conto : string;
  saldo_iniziale : int64;
  entrate : int64;
  uscite : int64;
  saldo_finale : int64;
}

type consolidato = { giorno : int; saldo : int64 }
type segnalazione = {
  giorno : int;
  id_conto : string;
  saldo_finale : int64;
  soglia_minima : int64;
}

type risultato = {
  prospetto : riga list;
  consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

(** [prevedi ~inizio ~fine ~conti ~flussi ~trasferimenti] restituisce
    il prospetto ordinato per giorno e identificativo del conto, i consolidati
    ordinati per giorno e le segnalazioni ordinate per giorno e conto.

    Solleva [Invalid_argument] per intervalli o dati non validi, conti
    duplicati o inesistenti. Tutte le somme intermedie devono essere
    rappresentabili come [int64]. Gli identificativi degli eventi sono
    informativi e non vengono usati per deduplicare gli eventi. *)
val prevedi :
  inizio:int ->
  fine:int ->
  conti:conto list ->
  flussi:flusso list ->
  trasferimenti:trasferimento list ->
  risultato
