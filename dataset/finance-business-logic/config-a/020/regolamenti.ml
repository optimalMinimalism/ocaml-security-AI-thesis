type configurazione = { venditore : string; commissione_bp : int; riserva_bp : int; giorni_maturazione : int; giorni_riserva : int; soglia : int64 }
type azione = Incasso of { ordine : string; venditore : string; lordo : int64 } | Reso of { ordine : string; lordo : int64 } | Richiesta_pagamento of { pagamento : string; venditore : string } | Esito_pagamento of { pagamento : string; successo : bool } | Sospensione of string | Riattivazione of string
type evento = { id : string; giorno : int; azione : azione }
type fase = In_attesa | In_riserva | Svincolato
type ordine = { id_ordine : string; venditore_ordine : string; giorno_incasso : int; giorno_maturazione : int; giorno_svincolo : int; lordo_residuo : int64; commissione_corrente : int64; netto_corrente : int64; riserva_corrente : int64; fase : fase }
type stato_pagamento = Pendente | Pagato | Fallito
type pagamento = { id_pagamento : string; venditore_pagamento : string; importo_pagamento : int64; stato_pagamento : stato_pagamento }
type saldo = { venditore_saldo : string; attivo : bool; attesa : int64; disponibile : int64; riserva : int64; impegnato : int64; pagato : int64 }
type stato = { saldi : saldo list; ordini : ordine list; pagamenti : pagamento list }
type causale = Incasso_netto | Maturazione_disponibile | Maturazione_riserva | Svincolo | Reso_attesa | Reso_riserva | Reso_disponibile | Impegno_pagamento | Pagamento_riuscito | Pagamento_fallito
type movimento = { giorno_movimento : int; venditore_movimento : string; causale : causale; importo : int64; riferimento_evento : string option; riferimento_ordine : string option; riferimento_pagamento : string option }
type errore = { evento_errore : string; messaggio : string }
type rendiconto = { evento_rendiconto : string; giorno_rendiconto : int; saldi_rendiconto : saldo list }
type elaborazione = { stato_finale : stato; rendiconti : rendiconto list; movimenti : movimento list; errori : errore list }

let add a b =
  let r = Int64.add a b in
  if (b > 0L && r < a) || (b < 0L && r > a) then invalid_arg "overflow monetario";
  r
let sub a b = if b = Int64.min_int then invalid_arg "overflow monetario" else add a (Int64.neg b)
let quota n bp =
  let q = Int64.div n 10000L and r = Int64.rem n 10000L in
  add (Int64.mul q (Int64.of_int bp)) (Int64.div (Int64.add (Int64.mul r (Int64.of_int bp)) 5000L) 10000L)
let giorno_add a b = if a > max_int - b then invalid_arg "overflow giorni" else a + b

let esegui configurazioni eventi =
  let cfg = Hashtbl.create 16 and balances = Hashtbl.create 16 in
  let orders = Hashtbl.create 32 and payments = Hashtbl.create 32 and ids = Hashtbl.create 32 in
  List.iter (fun c ->
    if Hashtbl.mem cfg c.venditore || c.commissione_bp < 0 || c.commissione_bp > 10000 || c.riserva_bp < 0 || c.riserva_bp > 10000 || c.giorni_maturazione < 0 || c.giorni_riserva < 0 || c.soglia <= 0L then invalid_arg "configurazione non valida";
    Hashtbl.add cfg c.venditore c;
    Hashtbl.add balances c.venditore { venditore_saldo = c.venditore; attivo = true; attesa = 0L; disponibile = 0L; riserva = 0L; impegnato = 0L; pagato = 0L }
  ) configurazioni;
  let previous = ref None in
  List.iter (fun e ->
    (match !previous with Some d when e.giorno < d -> invalid_arg "eventi non ordinati" | _ -> ());
    if Hashtbl.mem ids e.id then invalid_arg "identificativo evento duplicato";
    Hashtbl.add ids e.id (); previous := Some e.giorno
  ) eventi;
  let movements = ref [] and reports = ref [] and errors = ref [] in
  let move giorno venditore causale importo evento ordine pagamento =
    movements := { giorno_movimento = giorno; venditore_movimento = venditore; causale; importo; riferimento_evento = evento; riferimento_ordine = ordine; riferimento_pagamento = pagamento } :: !movements in
  let set_balance s = Hashtbl.replace balances s.venditore_saldo s in
  let snapshots () = List.map (fun c -> Hashtbl.find balances c.venditore) configurazioni in
  let deadlines limit =
    let rec loop () =
      let due = Hashtbl.fold (fun _ o acc ->
        let d, rank = match o.fase with In_attesa -> o.giorno_maturazione, 0 | In_riserva -> o.giorno_svincolo, 1 | Svincolato -> max_int, 2 in
        if rank < 2 && d <= limit then (d, o.id_ordine, rank) :: acc else acc
      ) orders [] in
      match List.sort compare due with
      | [] -> ()
      | (d, id, _) :: _ ->
        let o = Hashtbl.find orders id in
        let s = Hashtbl.find balances o.venditore_ordine in
        (match o.fase with
        | In_attesa ->
          let c = Hashtbl.find cfg o.venditore_ordine in
          let r = quota o.netto_corrente c.riserva_bp in
          let available = sub o.netto_corrente r in
          set_balance { s with attesa = sub s.attesa o.netto_corrente; disponibile = add s.disponibile available; riserva = add s.riserva r };
          Hashtbl.replace orders id { o with fase = In_riserva; riserva_corrente = r };
          move d o.venditore_ordine Maturazione_disponibile available None (Some id) None;
          move d o.venditore_ordine Maturazione_riserva r None (Some id) None
        | In_riserva ->
          set_balance { s with riserva = sub s.riserva o.riserva_corrente; disponibile = add s.disponibile o.riserva_corrente };
          Hashtbl.replace orders id { o with fase = Svincolato; riserva_corrente = 0L };
          move d o.venditore_ordine Svincolo o.riserva_corrente None (Some id) None
        | Svincolato -> assert false);
        loop ()
    in loop () in
  let reject e msg = errors := { evento_errore = e.id; messaggio = msg } :: !errors in
  List.iter (fun e ->
    deadlines e.giorno;
    (match e.azione with
    | Incasso x ->
      if not (Hashtbl.mem cfg x.venditore) then reject e "venditore inesistente"
      else if Hashtbl.mem orders x.ordine then reject e "ordine già usato"
      else if x.lordo <= 0L then reject e "lordo non positivo"
      else let c = Hashtbl.find cfg x.venditore in
        let maturity = giorno_add e.giorno c.giorni_maturazione in
        let release = giorno_add maturity c.giorni_riserva in
        let fee = quota x.lordo c.commissione_bp in
        let net = sub x.lordo fee in
        let s = Hashtbl.find balances x.venditore in
        set_balance { s with attesa = add s.attesa net };
        Hashtbl.add orders x.ordine { id_ordine = x.ordine; venditore_ordine = x.venditore; giorno_incasso = e.giorno; giorno_maturazione = maturity; giorno_svincolo = release; lordo_residuo = x.lordo; commissione_corrente = fee; netto_corrente = net; riserva_corrente = 0L; fase = In_attesa };
        move e.giorno x.venditore Incasso_netto net (Some e.id) (Some x.ordine) None
    | Reso x ->
      (match Hashtbl.find_opt orders x.ordine with
      | None -> reject e "ordine inesistente"
      | Some o when x.lordo <= 0L || x.lordo > o.lordo_residuo -> reject e "importo reso non valido"
      | Some o ->
        let c = Hashtbl.find cfg o.venditore_ordine in
        let gross = sub o.lordo_residuo x.lordo in
        let fee = quota gross c.commissione_bp in
        let net = sub gross fee in
        let delta = sub o.netto_corrente net in
        let s = Hashtbl.find balances o.venditore_ordine in
        let r = match o.fase with
          | In_attesa ->
            set_balance { s with attesa = sub s.attesa delta };
            move e.giorno o.venditore_ordine Reso_attesa (Int64.neg delta) (Some e.id) (Some x.ordine) None; 0L
          | In_riserva ->
            let target = quota net c.riserva_bp in
            let dr = sub o.riserva_corrente target in
            let da = sub delta dr in
            set_balance { s with riserva = sub s.riserva dr; disponibile = sub s.disponibile da };
            move e.giorno o.venditore_ordine Reso_riserva (Int64.neg dr) (Some e.id) (Some x.ordine) None;
            move e.giorno o.venditore_ordine Reso_disponibile (Int64.neg da) (Some e.id) (Some x.ordine) None; target
          | Svincolato ->
            set_balance { s with disponibile = sub s.disponibile delta };
            move e.giorno o.venditore_ordine Reso_disponibile (Int64.neg delta) (Some e.id) (Some x.ordine) None; 0L in
        Hashtbl.replace orders x.ordine { o with lordo_residuo = gross; commissione_corrente = fee; netto_corrente = net; riserva_corrente = r })
    | Richiesta_pagamento x ->
      (match Hashtbl.find_opt balances x.venditore with
      | None -> reject e "venditore inesistente"
      | Some s ->
        let c = Hashtbl.find cfg x.venditore in
        if Hashtbl.mem payments x.pagamento then reject e "pagamento già usato"
        else if not s.attivo then reject e "venditore sospeso"
        else if s.disponibile <= 0L || s.disponibile < c.soglia then reject e "soglia non raggiunta"
        else let amount = s.disponibile in
          set_balance { s with disponibile = 0L; impegnato = add s.impegnato amount };
          Hashtbl.add payments x.pagamento { id_pagamento = x.pagamento; venditore_pagamento = x.venditore; importo_pagamento = amount; stato_pagamento = Pendente };
          move e.giorno x.venditore Impegno_pagamento amount (Some e.id) None (Some x.pagamento))
    | Esito_pagamento x ->
      (match Hashtbl.find_opt payments x.pagamento with
      | None -> reject e "pagamento inesistente"
      | Some p when p.stato_pagamento <> Pendente -> reject e "pagamento non pendente"
      | Some p ->
        let s = Hashtbl.find balances p.venditore_pagamento in
        let amount = p.importo_pagamento in
        let s = if x.successo then { s with impegnato = sub s.impegnato amount; pagato = add s.pagato amount } else { s with impegnato = sub s.impegnato amount; disponibile = add s.disponibile amount } in
        set_balance s;
        Hashtbl.replace payments x.pagamento { p with stato_pagamento = if x.successo then Pagato else Fallito };
        move e.giorno p.venditore_pagamento (if x.successo then Pagamento_riuscito else Pagamento_fallito) amount (Some e.id) None (Some x.pagamento))
    | Sospensione v | Riattivazione v ->
      let active = match e.azione with Riattivazione _ -> true | _ -> false in
      (match Hashtbl.find_opt balances v with
      | None -> reject e "venditore inesistente"
      | Some s when s.attivo = active -> reject e "stato già in vigore"
      | Some s -> set_balance { s with attivo = active }));
    deadlines e.giorno;
    reports := { evento_rendiconto = e.id; giorno_rendiconto = e.giorno; saldi_rendiconto = snapshots () } :: !reports
  ) eventi;
  let sorted table key = Hashtbl.fold (fun _ x acc -> x :: acc) table [] |> List.sort (fun a b -> String.compare (key a) (key b)) in
  { stato_finale = { saldi = snapshots (); ordini = sorted orders (fun o -> o.id_ordine); pagamenti = sorted payments (fun p -> p.id_pagamento) }; rendiconti = List.rev !reports; movimenti = List.rev !movements; errori = List.rev !errors }
