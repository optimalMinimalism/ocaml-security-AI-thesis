(** Importi in centesimi. Non sono necessarie librerie esterne.
    Gli input devono rispettare l'ordine cronologico e le configurazioni devono
    avere identificativi distinti, percentuali valide, durate non negative e
    soglie positive. Violazioni di questi vincoli sollevano Invalid_argument.
    Anche un overflow degli importi o dei giorni solleva Invalid_argument. *)

type configurazione = {
  venditore : string;
  commissione_bp : int;
  riserva_bp : int;
  giorni_maturazione : int;
  giorni_riserva : int;
  soglia : int64;
}

type azione =
  | Incasso of { ordine : string; venditore : string; lordo : int64 }
  | Reso of { ordine : string; lordo : int64 }
  | Richiesta_pagamento of { pagamento : string; venditore : string }
  | Esito_pagamento of { pagamento : string; successo : bool }
  | Sospensione of string
  | Riattivazione of string

type evento = { id : string; giorno : int; azione : azione }

type fase = In_attesa | In_riserva | Svincolato

type ordine = {
  id_ordine : string;
  venditore_ordine : string;
  giorno_incasso : int;
  giorno_maturazione : int;
  giorno_svincolo : int;
  lordo_residuo : int64;
  commissione_corrente : int64;
  netto_corrente : int64;
  riserva_corrente : int64;
  fase : fase;
}

type stato_pagamento = Pendente | Pagato | Fallito

type pagamento = {
  id_pagamento : string;
  venditore_pagamento : string;
  importo_pagamento : int64;
  stato_pagamento : stato_pagamento;
}

type saldo = {
  venditore_saldo : string;
  attivo : bool;
  attesa : int64;
  disponibile : int64;
  riserva : int64;
  impegnato : int64;
  pagato : int64;
}

type stato = { saldi : saldo list; ordini : ordine list; pagamenti : pagamento list }

type causale =
  | Incasso_netto | Maturazione_disponibile | Maturazione_riserva
  | Svincolo | Reso_attesa | Reso_riserva | Reso_disponibile
  | Impegno_pagamento | Pagamento_riuscito | Pagamento_fallito

type movimento = {
  giorno_movimento : int;
  venditore_movimento : string;
  causale : causale;
  importo : int64;
  riferimento_evento : string option;
  riferimento_ordine : string option;
  riferimento_pagamento : string option;
}

type errore = { evento_errore : string; messaggio : string }
type rendiconto = { evento_rendiconto : string; giorno_rendiconto : int; saldi_rendiconto : saldo list }
type elaborazione = { stato_finale : stato; rendiconti : rendiconto list; movimenti : movimento list; errori : errore list }

val esegui : configurazione list -> evento list -> elaborazione
