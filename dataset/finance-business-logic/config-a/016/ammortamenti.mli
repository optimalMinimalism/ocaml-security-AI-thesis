(** Importi espressi in centesimi di euro. *)
type mese = { anno : int; numero : int }

type cespite = {
  id : string;
  costo : int64;
  valore_residuo : int64;
  inizio : mese;
  durata_mesi : int;
  inattivi : mese list;
  dismissione : mese option;
}

type riga_mensile = {
  mese : mese;
  quota : int64;
  cumulato : int64;
  valore_contabile : int64;
}

type piano = {
  cespite_id : string;
  calendario : riga_mensile list;
  valore_alla_dismissione : int64 option;
}

type riepilogo_annuale = {
  anno : int;
  quota_totale : int64;
  valore_contabile_totale : int64;
}

type risultato = {
  piani : piano list;
  riepiloghi : riepilogo_annuale list;
}

type errore = Input_non_valido of string | Overflow of string

(** I piani sono ordinati per identificativo e i calendari per mese.
    I riepiloghi coprono tutti gli anni dal primo inizio all'ultimo mese
    di calendario o di dismissione. I cespiti non ancora iniziati e quelli
    dismessi entro fine anno non contribuiscono al valore contabile totale.
    Restituisce un errore per input non valido o overflow degli importi
    aggregati o dell'anno. *)
val calcola : cespite list -> (risultato, errore) result
