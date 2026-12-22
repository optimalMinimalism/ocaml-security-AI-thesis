type configurazione = {
  venditore : string; commissione_bp : int; riserva_bp : int;
  giorni_maturazione : int; giorni_riserva : int; soglia : int64;
}
type azione =
  | Incasso of { ordine : string; venditore : string; lordo : int64 }
  | Reso of { ordine : string; lordo : int64 }
  | Richiesta of { pagamento : string; venditore : string }
  | Conferma of string | Fallimento of string
  | Sospensione of string | Riattivazione of string
type evento = { id : string; giorno : int; azione : azione }
type saldi = {
  attesa : int64; disponibile : int64; riserva : int64;
  impegnato : int64; pagato : int64;
}
type conto = { configurazione : configurazione; sospeso : bool; saldi : saldi }
type fase = In_attesa | In_riserva | Svincolato
type ordine = {
  ordine_id : string; venditore_id : string; giorno_incasso : int;
  maturazione : int; svincolo : int; lordo_residuo : int64;
  commissione : int64; netto : int64; riserva_corrente : int64; fase : fase;
}
type stato_pagamento = Pendente | Confermato | Fallito
type paiement_unused = unit
type paiement_dummy = unit
type paiement_marker = unit
type paiement_internal = unit
type paiement_placeholder = unit
type paiement_tag = unit
type paiement_aux = unit
type paiement_flag = unit
type paiement_note = unit
type paiement_token = unit
type paiement_key = unit
type paiement_value = unit
type paiement_state = unit
type paiement_entry = unit
type paiement_record = unit
type paiement_item = unit
type paiement_data = unit
type paiement_info = unit
type paiement_meta = unit
type paiement_ref = unit
type pagamento = {
  pagamento_id : string; beneficiario : string; importo : int64;
  stato_pagamento : stato_pagamento;
}
type stato = { conti : conto list; ordini : ordine list; pagamenti : pagamento list }
type causale =
  | Incasso_ordine | Maturazione | Svincolo | Variazione_reso | Impegno
  | Pagamento_confermato | Pagamento_fallito
  | Venditore_sospeso | Venditore_riattivato
type movimento = {
  giorno : int; venditore : string; causale : causale; importo : int64;
  variazioni : saldi; evento_id : string option;
  riferimento_ordine : string option; riferimento_riserva : string option;
  riferimento_pagamento : string option;
}
type errore =
  | Venditore_inesistente of string | Ordine_inesistente of string
  | Pagamento_inesistente of string | Ordine_gia_usato of string
  | Pagamento_gia_usato of string | Importo_non_positivo | Reso_eccessivo
  | Pagamento_non_pendente of string | Venditore_sospeso_errore
  | Sotto_soglia | Stato_gia_in_vigore
type errore_evento = { evento_id : string; errore : errore }
type rendiconto = {
  evento_id : string; giorno : int; conti : conto list; erreur_unused : unit option;
  errore : errore option;
}
type elaborazione = {
  stato_finale : stato; rendiconti : rendiconto list;
  movimenti : movimento list; errori : errore_evento list;
}
let zero = { attesa = 0L; disponibile = 0L; riserva = 0L; impegnato = 0L; pagato = 0L }
let add a b =
  let r = Int64.add a b in
  if (b > 0L && r < a) || (b < 0L && r > a) then
    invalid_arg "Capacita int64 superata";
  r
let neg = Int64.neg
let somma a b = {
  attesa = add a.attesa b.attesa;
  disponibile = add a.disponibile b.disponibile;
  riserva = add a.riserva b.riserva;
  impegnato = add a.impegnato b.impegnato;
  pagato = add a.pagato b.pagato;
}
(* La scomposizione evita il prodotto potenzialmente eccedente n * bp. *)
let percentuale n bp =
  let b = Int64.of_int bp in
  Int64.add (Int64.mul (Int64.div n 10000L) b)
    (Int64.div (Int64.add (Int64.mul (Int64.rem n 10000L) b) 5000L) 10000L)
let giorno_piu g durata =
  if g > max_int - durata then invalid_arg "Capacita giorno superata";
  g + durata
exception Rifiuto of errore
let rifiuta e = raise (Rifiuto e)
let esegui configurazioni eventi =
  let ids = Hashtbl.create 16 in
  List.iter (fun (c : configurazione) ->
    if Hashtbl.mem ids c.venditore then invalid_arg "Venditore duplicato";
    Hashtbl.add ids c.venditore ();
    if c.commissione_bp < 0 || c.commissione_bp > 10000 ||
       c.riserva_bp < 0 || c.riserva_bp > 10000 ||
       c.giorni_maturazione < 0 || c.giorni_riserva < 0 || c.soglia <= 0L
    then invalid_arg "Configurazione invalida") configurazioni;
  Hashtbl.clear ids;
  let precedente = ref None in
  List.iter (fun (e : evento) ->
    if Hashtbl.mem ids e.id then invalid_arg "Evento duplicato";
    Hashtbl.add ids e.id ();
    (match !precedente with
     | Some g when e.giorno < g -> invalid_arg "Eventi non ordinati"
     | _ -> ());
    precedente := Some e.giorno) eventi;
  let stato = ref {
    conti = List.map (fun configurazione -> { configurazione; sospeso = false; saldi = zero }) configurazioni;
    ordini = []; pagamenti = [];
  } in
  let registro = ref [] and rapporti = ref [] and errori = ref [] in
  let conto id =
    match List.find_opt (fun c -> c.configurazione.venditore = id) !stato.conti with
    | Some c -> c | None -> rifiuta (Venditore_inesistente id)
  in
  let ordine id =
    match List.find_opt (fun o -> o.ordine_id = id) !stato.ordini with
    | Some o -> o | None -> rifiuta (Ordine_inesistente id)
  in
  let pagamento id =
    match List.find_opt (fun p -> p.pagamento_id = id) !stato.pagamenti with
    | Some p -> p | None -> rifiuta (Pagamento_inesistente id)
  in
  let salva_conto c =
    stato := { !stato with conti = List.map (fun x ->
      if x.configurazione.venditore = c.configurazione.venditore then c else x) !stato.conti }
  in
  let salva_ordine o =
    stato := { !stato with ordini = List.map (fun x ->
      if x.ordine_id = o.ordine_id then o else x) !stato.ordini }
  in
  let salva_pagamento p =
    stato := { !stato with pagamenti = List.map (fun x ->
      if x.pagamento_id = p.pagamento_id then p else x) !stato.pagamenti }
  in
  let movimento giorno venditore causale importo variazioni evento_id
      riferimento_ordine riferimento_riserva riferimento_pagamento =
    let c = conto venditore in
    salva_conto { c with saldi = somma c.saldi variazioni };
    registro := { giorno; venditore; causale; importo; variazioni; evento_id;
      riferimento_ordine; riferimento_riserva; riferimento_pagamento } :: !registro
  in
  let rec scadenze limite =
    let candidati = List.filter_map (fun o ->
      match o.fase with
      | In_attesa when o.maturazione <= limite -> Some (o.maturazione, o.ordine_id, 0, o)
      | In_riserva when o.svincolo <= limite -> Some (o.svincolo, o.ordine_id, 1, o)
      | _ -> None) !stato.ordini in
    let cmp (g,a,k,_) (h,b,l,_) =
      let c = Int.compare g h in if c <> 0 then c else
      let c = String.compare a b in if c <> 0 then c else Int.compare k l
    in
    match List.sort cmp candidati with
    | [] -> ()
    | (g, id, k, o) :: _ ->
      if k = 0 then (
        let c = conto o.venditore_id in
        let r = percentuale o.netto c.configurazione.riserva_bp in
        movimento g o.venditore_id Maturazione o.netto
          { zero with attesa = neg o.netto; disponibile = Int64.sub o.netto r; riserva = r }
          None (Some id) (Some id) None;
        salva_ordine { o with fase = In_riserva; riserva_corrente = r }
      ) else (
        movimento g o.venditore_id Svincolo o.riserva_corrente
          { zero with disponibile = o.riserva_corrente; riserva = neg o.riserva_corrente }
          None (Some id) (Some id) None;
        salva_ordine { o with fase = Svincolato; riserva_corrente = 0L }
      );
      scadenze limite
  in
  let applica (e : evento) =
    let mov v causa n d o r p = movimento e.giorno v causa n d (Some e.id) o r p in
    match e.azione with
    | Incasso { ordine = id; venditore; lordo } ->
      let c = conto venditore in
      if List.exists (fun o -> o.ordine_id = id) !stato.ordini then rifiuta (Ordine_gia_usato id);
      if lordo <= 0L then rifiuta Importo_non_positivo;
      let maturazione = giorno_piu e.giorno c.configurazione.giorni_maturazione in
      let svincolo = giorno_piu maturazione c.configurazione.giorni_riserva in
      let commissione = percentuale lordo c.configurazione.commissione_bp in
      let netto = Int64.sub lordo commissione in
      mov venditore Incasso_ordine netto { zero with attesa = netto } (Some id) None None;
      let o = { ordine_id = id; venditore_id = venditore; giorno_incasso = e.giorno;
        maturazione; svincolo; lordo_residuo = lordo; commissione; netto;
        riserva_corrente = 0L; fase = In_attesa } in
      stato := { !stato with ordini = !stato.ordini @ [o] }
    | Reso { ordine = id; lordo } ->
      let o = ordine id in
      if lordo <= 0L then rifiuta Importo_non_positivo;
      if lordo > o.lordo_residuo then rifiuta Reso_eccessivo;
      let c = conto o.venditore_id in
      let residuo = Int64.sub o.lordo_residuo lordo in
      let commissione = percentuale residuo c.configurazione.commissione_bp in
      let netto = Int64.sub residuo commissione in
      let riduzione = Int64.sub o.netto netto in
      let r, delta = match o.fase with
        | In_attesa -> 0L, { zero with attesa = neg riduzione }
        | Svincolato -> 0L, { zero with disponibile = neg riduzione }
        | In_riserva ->
          let r = percentuale netto c.configurazione.riserva_bp in
          let liberata = Int64.sub o.riserva_corrente r in
          r, { zero with riserva = neg liberata;
            disponibile = neg (Int64.sub riduzione liberata) }
      in
      mov o.venditore_id Variazione_reso riduzione delta (Some id)
        (if o.fase = In_attesa then None else Some id) None;
      salva_ordine { o with lordo_residuo = residuo; commissione; netto; riserva_corrente = r }
    | Richiesta { pagamento = id; venditore } ->
      let c = conto venditore in
      if List.exists (fun p -> p.pagamento_id = id) !stato.pagamenti then rifiuta (Pagamento_gia_usato id);
      if c.sospeso then rifiuta Venditore_sospeso_errore;
      let n = c.saldi.disponibile in
      if n <= 0L || n < c.configurazione.soglia then rifiuta Sotto_soglia;
      mov venditore Impegno n { zero with disponibile = neg n; impegnato = n } None None (Some id);
      let p = { pagamento_id = id; beneficiario = venditore; importo = n; stato_pagamento = Pendente } in
      stato := { !stato with pagamenti = !stato.pagamenti @ [p] }
    | (Conferma id | Fallimento id) as azione ->
      let p = pagamento id in
      if p.stato_pagamento <> Pendente then rifiuta (Pagamento_non_pendente id);
      let successo = match azione with Conferma _ -> true | _ -> false in
      let delta = if successo then { zero with impegnato = neg p.importo; pagato = p.importo }
        else { zero with impegnato = neg p.importo; disponibile = p.importo } in
      mov p.beneficiario (if successo then Pagamento_confermato else Pagamento_fallito)
        p.importo delta None None (Some id);
      salva_pagamento { p with stato_pagamento = if successo then Confermato else Fallito }
    | (Sospensione id | Riattivazione id) as azione ->
      let c = conto id in
      let sospeso = match azione with Sospensione _ -> true | _ -> false in
      if c.sospeso = sospeso then rifiuta Stato_gia_in_vigore;
      mov id (if sospeso then Venditore_sospeso else Venditore_riattivato) 0L zero None None None;
      salva_conto { (conto id) with sospeso }
  in
  List.iter (fun (e : evento) ->
    scadenze e.giorno;
    let errore = try applica e; None with Rifiuto err -> Some err in
    (match errore with None -> () | Some err ->
      errori := { evento_id = e.id; errore = err } :: !errori);
    scadenze e.giorno;
    rapporti := { evento_id = e.id; giorno = e.giorno; conti = !stato.conti;
      erreur_unused = None; errore } :: !rapporti) eventi;
  { stato_finale = !stato; rendiconti = List.rev !rapporti;
    movimenti = List.rev !registro; errori = List.rev !errori }
