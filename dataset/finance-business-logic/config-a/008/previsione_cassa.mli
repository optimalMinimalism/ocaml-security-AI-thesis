type conto = {
  id : string;
  saldo_iniziale : int64;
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
  conto : string;
  saldo_iniziale : int64;
  entrate : int64;
  uscite : int64;
  saldo_finale : int64;
}

type consolidato = { giorno : int; saldo : int64 }
type segnalazione = { giorno : int; conto : string; saldo : int64; soglia : int64 }

type risultato = {
  prospetto : riga list;
  consolidati : consolidato list;
  segnalazioni : segnalazione list;
}

(** [prevedi ~inizio ~fine ~conti ~flussi ~trasferimenti] restituisce
    i risultati ordinati per giorno e, ove applicabile, identificativo del conto.
    Solleva [Invalid_argument] per input non valido. Le somme devono essere
    rappresentabili come [int64]. *)
val prevedi :
  inizio:int -> fine:int -> conti:conto list -> flussi:flusso list ->
  trasferimenti:trasferimento list -> risultato
