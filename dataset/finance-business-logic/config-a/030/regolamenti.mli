(** OCaml 5.x; solo libreria standard. Gli importi sono centesimi.
    Configurazioni invalide, eventi non ordinati, ID evento duplicati e
    superamento della capacita di int/int64 sollevano Invalid_argument.
    Gli altri errori sono restituiti senza interrompere l'elaborazione. *)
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
  | Richiesta of { pagamento : string; venditore : string }
  | Conferma of string
  | Fallimento of string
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
type conto = { configurazione : configurazione; sospeso : bool; saldi : saldi }
type fase = In_attesa | In_riserva | Svincolato
type ordine = {
  ordine_id : string;
  venditore_id : string;
  giorno_incasso : int;
  maturazione : int;
  svincolo : int;
  lordo_residuo : int64;
  commissione : int64;
  netto : int64;
  riserva_corrente : int64;
  fase : fase;
}
type stato_pagamento = Pendente | Confermato | Fallito
type pagamento = {
  pagamento_id : string;
  beneficiario : string;
  importo : int64;
  stato_pagamento : stato_pagamento;
}
type stato = { conti : conto list; ordini : ordine list; pagamenti : pagamento list }
type causale =
  | Incasso_ordine | Maturazione | Svincolo | Variazione_reso
  | Impegno | Pagamento_confermato | Pagamento_fallito
  | Venditore_sospeso | Venditore_riattivato
type movimento = {
  giorno : int;
  venditore : string;
  causale : causale;
  importo : int64;
  variazioni : saldi;
  evento_id : string option;
  riferimento_ordine : string option;
  riferimento_riserva : string option;
  riferimento_pagamento : string option;
}
type errore =
  | Venditore_inesistente of string
  | Ordine_inesistente of string
  | Pagamento_inesistente of string
  | Ordine_gia_usato of string
  | Pagamento_gia_usato of string
  | Importo_non_positivo
  | Reso_eccessivo
  | Pagamento_non_pendente of string
  | Venditore_sospeso_errore
  | Sotto_soglia
  | Stato_gia_in_vigore
type errore_evento = { evento_id : string; errore : errore }
type rendiconto = {
  evento_id : string;
  giorno : int;
  conti : conto list;
  errore : errore option;
}
type elaborazione = {
  stato_finale : stato;
  rendiconti : rendiconto list;
  movimenti : movimento list;
  errori : errore_evento list;
}
(** I conti seguono l'ordine delle configurazioni; ordini e pagamenti
    seguono l'ordine di creazione. Il registro segue l'ordine di esecuzione.
    Le variazioni sono firmate; importo e' la grandezza positiva del movimento.
    L'ID riserva coincide con l'ID ordine. Le scadenze non hanno evento_id.
    I rendiconti sono istantanee immutabili successive alle scadenze immediate. *)
val esegui : configurazione list -> evento list -> elaborazione
