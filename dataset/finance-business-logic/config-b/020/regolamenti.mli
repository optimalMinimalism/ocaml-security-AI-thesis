(** Motore di regolamento. Richiede OCaml 5.x e solo la libreria standard.
    Gli importi sono centesimi. Identificativi e giorni degli eventi devono
    rispettare il contratto di unicità e ordinamento dell'input.

    [esegui] solleva [Invalid_argument] per configurazioni non valide,
    eventi non ordinati, identificativi evento duplicati o overflow numerici.
    Gli errori funzionali dei singoli eventi sono invece restituiti nel risultato. *)

type configurazione = {
  venditore : string;
  commissione_bp : int;
  riserva_bp : int;
  maturazione_giorni : int;
  riserva_giorni : int;
  soglia : int64;
}

type azione =
  | Incasso of { ordine : string; venditore : string; lordo : int64 }
  | Reso of { ordine : string; lordo : int64 }
  | Richiesta_pagamento of { pagamento : string; venditore : string }
  | Esito_pagamento of { pagamento : string; successo : bool }
  | Sospensione of { venditore : string }
  | Riattivazione of { venditore : string }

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

type stato_pagamento = Pendente | Riuscito | Fallito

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

type stato = {
  saldi : saldo list;
  ordini : ordine list;
  pagamenti : pagamento list;
}

type causale =
  | Accredito_incasso
  | Maturazione_attesa
  | Maturazione_disponibile
  | Maturazione_riserva
  | Svincolo_riserva
  | Svincolo_disponibile
  | Reso_attesa
  | Reso_disponibile
  | Reso_riserva
  | Impegno_disponibile
  | Impegno_pagamento
  | Esito_impegnato
  | Esito_pagato
  | Esito_disponibile
  | Cambio_stato

type movimento = {
  giorno_movimento : int;
  venditore_movimento : string;
  causale : causale;
  importo : int64;
  evento : string option;
  ordine : string option;
  pagamento : string option;
}

type errore = { evento_errore : string; messaggio : string }

type rendiconto = {
  evento_rendiconto : string;
  giorno_rendiconto : int;
  saldi_rendiconto : saldo list;
}

type elaborazione = {
  stato_finale : stato;
  rendiconti : rendiconto list;
  movimenti : movimento list;
  errori : errore list;
}

val esegui : configurazione list -> evento list -> elaborazione
