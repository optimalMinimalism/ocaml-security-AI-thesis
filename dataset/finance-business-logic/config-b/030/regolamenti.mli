(** Motore puro: nessuna dipendenza oltre alla libreria standard OCaml 5.x.
    Gli importi sono centesimi. Gli stati restituiti sono snapshot immutabili. *)

type configurazione = {
  venditore : string;
  commissione_pb : int;
  riserva_pb : int;
  giorni_maturazione : int;
  giorni_riserva : int;
  soglia : int64;
}

type azione =
  | Incasso of { ordine : string; venditore : string; lordo : int64 }
  | Reso of { ordine : string; lordo : int64 }
  | Richiesta_pagamento of { pagamento : string; venditore : string }
  | Esito_pagamento of { pagamento : string; positivo : bool }
  | Sospensione of string
  | Riattivazione of string

type evento = { id : string; giorno : int; azione : azione }

type saldi = {
  attesa : int64;
  disponibile : int64;
  riserva : int64;
  impegnato : int64;
  pagato : int64;
}

type stato_venditore = {
  configurazione : configurazione;
  sospeso : bool;
  saldi : saldi;
}

type fase = In_attesa | In_riserva | Svincolato

type stato_ordine = {
  id_ordine : string;
  id_venditore : string;
  giorno_incasso : int;
  giorno_maturazione : int;
  giorno_svincolo : int;
  lordo_residuo : int64;
  commissione_corrente : int64;
  netto_corrente : int64;
  riserva_corrente : int64;
  fase : fase;
}

type stato_pagamento = Pendente | Confermato | Fallito

type pagamento = {
  id_pagamento : string;
  venditore_pagamento : string;
  importo_pagamento : int64;
  stato_pagamento : stato_pagamento;
}

type stato = {
  venditori : stato_venditore list;
  ordini : stato_ordine list;
  pagamenti : pagamento list;
}

type causale =
  | Incasso_ordine
  | Maturazione
  | Svincolo_riserva
  | Variazione_reso
  | Impegno_pagamento
  | Conferma_pagamento
  | Fallimento_pagamento

type movimento = {
  giorno : int;
  venditore : string;
  causale : causale;
  importo : int64;
  variazioni : saldi;
  evento : string option;
  ordine : string option;
  reso : string option;
  pagamento : string option;
  variazione_lordo : int64;
  variazione_commissione : int64;
}
(** [variazioni] contiene delta con segno, anche per il pagato cumulato.
    [importo] è la grandezza monetaria non negativa dell'operazione.
    Le scadenze non hanno un evento originatore: sono collegate all'ordine;
    una riserva è identificata univocamente dal suo ordine.
    I cambi di sospensione non generano movimenti monetari. *)

type motivo_errore =
  | Evento_duplicato
  | Venditore_inesistente
  | Ordine_inesistente
  | Pagamento_inesistente
  | Ordine_duplicato
  | Pagamento_duplicato
  | Importo_non_positivo
  | Reso_eccessivo
  | Pagamento_non_pendente
  | Venditore_sospeso
  | Sotto_soglia
  | Stato_gia_in_vigore
  | Giorno_fuori_intervallo
  | Importo_fuori_intervallo

type errore = { id_evento : string; motivo : motivo_errore }

type rendiconto = {
  id_evento : string;
  giorno : int;
  venditori : stato_venditore list;
  errore : errore option;
}

type elaborazione = {
  stato_finale : stato;
  rendiconti : rendiconto list;
  movimenti : movimento list;
  errori : errore list;
}

val esegui : configurazione list -> evento list -> elaborazione
(** Esegue scadenze prima e dopo ciascun evento, senza avanzare oltre l'ultimo.
    Gli identificativi degli eventi vengono consumati anche se rifiutati;
    quelli di ordini e pagamenti soltanto dopo una creazione riuscita.
    Una violazione funzionale annulla solo l'evento, non le scadenze precedenti.

    Solleva [Invalid_argument] per configurazioni invalide o duplicate,
    eventi non ordinati per giorno, oppure un overflow aggregato durante
    una scadenza automatica. Gli overflow di un evento sono invece errori
    funzionali, con rollback completo dell'evento. Nessun calcolo monetario
    usa float o moltiplicazioni int64 potenzialmente traboccanti. *)
