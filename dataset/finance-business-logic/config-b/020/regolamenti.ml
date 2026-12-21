type configurazione = {
  venditore : string; commissione_bp : int; riserva_bp : int;
  maturazione_giorni : int; riserva_giorni : int; soglia : int64;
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
  id_ordine : string; venditore_ordine : string; giorno_incasso : int;
  giorno_maturazione : int; giorno_svincolo : int; lordo_residuo : int64;
  commissione_corrente : int64; netto_corrente : int64;
  riserva_corrente : int64; fase : fase;
}

type stato_pagamento = Pendente | Riuscito | Fallito

type pagamento = {
  id_pagamento : string; venditore_pagamento : string;
  importo_pagamento : int64; stato_pagamento : stato_pagamento;
}

type saldo = {
  venditore_saldo : string; attivo : bool; attesa : int64;
  disponibile : int64; riserva : int64; impegnato : int64; pagato : int64;
}

type stato = { saldi : saldo list; ordini : ordine list; pagamenti : pagamento list }

type causale =
  | Accredito_incasso | Maturazione_attesa | Maturazione_disponibile
  | Maturazione_riserva | Svincolo_riserva | Svincolo_disponibile
  | Reso_attesa | Reso_disponibile | Reso_riserva
  | Impegno_disponibile | Impegno_pagamento | Esito_impegnato
  | Esito_pagato | Esito_disponibile | Cambio_stato

type movimento = {
  giorno_movimento : int; venditore_movimento : string; causale : causale;
  importo : int64; evento : string option; ordine : string option;
  pagamento : string option;
}

type errore = { evento_errore : string; messaggio : string }
type rendiconto = {
  evento_rendiconto : string; giorno_rendiconto : int; saldi_rendiconto : saldo list;
}
type elaborazione = {
  stato_finale : stato; rendiconti : rendiconto list;
  movimenti : movimento list; errori : errore list;
}

module M = Map.Make(String)

let add a b =
  let r = Int64.add a b in
  if (b > 0L && r < a) || (b < 0L && r > a) then
    invalid_arg "overflow monetario";
  r

let neg x =
  if x = Int64.min_int then invalid_arg "overflow monetario";
  Int64.neg x

let sub a b = add a (neg b)

(* La scomposizione evita il prodotto potenzialmente eccedente int64. *)
let percentuale x bp =
  let q = Int64.div x 10000L and r = Int64.rem x 10000L in
  let b = Int64.of_int bp in
  add (Int64.mul q b) (Int64.div (Int64.add (Int64.mul r b) 5000L) 10000L)

let giorno_piu giorno durata =
  if giorno > max_int - durata then invalid_arg "overflow giorno";
  giorno + durata

let esegui configurazioni eventi =
  let configs, saldi_iniziali =
    List.fold_left (fun (cs, ss) c ->
      if M.mem c.venditore cs then invalid_arg "venditore duplicato";
      if c.commissione_bp < 0 || c.commissione_bp > 10000 ||
         c.riserva_bp < 0 || c.riserva_bp > 10000 ||
         c.maturazione_giorni < 0 || c.riserva_giorni < 0 || c.soglia <= 0L
      then invalid_arg "configurazione non valida";
      let s = { venditore_saldo = c.venditore; attivo = true; attesa = 0L;
                disponibile = 0L; riserva = 0L; impegnato = 0L; pagato = 0L } in
      (M.add c.venditore c cs, M.add c.venditore s ss))
      (M.empty, M.empty) configurazioni
  in
  let _ = List.fold_left (fun (ids, precedente) e ->
    if M.mem e.id ids then invalid_arg "identificativo evento duplicato";
    (match precedente with Some g when e.giorno < g -> invalid_arg "eventi non ordinati" | _ -> ());
    (M.add e.id () ids, Some e.giorno)) (M.empty, None) eventi in
  let saldi = ref saldi_iniziali and ordini = ref M.empty and pagamenti = ref M.empty in
  let movimenti = ref [] and errori = ref [] and rendiconti = ref [] in
  let saldo v = M.find v !saldi in
  let salva_saldo s = saldi := M.add s.venditore_saldo s !saldi in
  let salva_ordine o = ordini := M.add o.id_ordine o !ordini in
  let salva_pagamento p = pagamenti := M.add p.id_pagamento p !pagamenti in
  let muovi giorno venditore causale importo evento ordine pagamento =
    movimenti := { giorno_movimento = giorno; venditore_movimento = venditore;
                   causale; importo; evento; ordine; pagamento } :: !movimenti
  in
  (* Ogni scadenza è selezionata globalmente per giorno, ordine e tipo.
     Uno svincolo a durata zero diventa selezionabile dopo la maturazione. *)
  let scadenze limite =
    let rec ciclo () =
      let candidato = M.fold (fun _ o migliore ->
        let c = match o.fase with
          | In_attesa -> Some (o.giorno_maturazione, o.id_ordine, 0)
          | In_riserva -> Some (o.giorno_svincolo, o.id_ordine, 1)
          | Svincolato -> None in
        match c with
        | Some (g, _, _) when g <= limite ->
            (match migliore with None -> c | Some x -> if Option.get c < x then c else migliore)
        | _ -> migliore) !ordini None in
      match candidato with
      | None -> ()
      | Some (g, id, tipo) ->
          let o = M.find id !ordini in
          let s = saldo o.venditore_ordine in
          if tipo = 0 then begin
            let c = M.find o.venditore_ordine configs in
            let r = percentuale o.netto_corrente c.riserva_bp in
            let d = sub o.netto_corrente r in
            salva_saldo { s with attesa = sub s.attesa o.netto_corrente;
              disponibile = add s.disponibile d; riserva = add s.riserva r };
            salva_ordine { o with fase = In_riserva; riserva_corrente = r };
            muovi g o.venditore_ordine Maturazione_attesa (neg o.netto_corrente) None (Some id) None;
            muovi g o.venditore_ordine Maturazione_disponibile d None (Some id) None;
            muovi g o.venditore_ordine Maturazione_riserva r None (Some id) None
          end else begin
            let r = o.riserva_corrente in
            salva_saldo { s with riserva = sub s.riserva r; disponibile = add s.disponibile r };
            salva_ordine { o with fase = Svincolato; riserva_corrente = 0L };
            muovi g o.venditore_ordine Svincolo_riserva (neg r) None (Some id) None;
            muovi g o.venditore_ordine Svincolo_disponibile r None (Some id) None
          end;
          ciclo ()
    in ciclo ()
  in
  let applica e =
    let errore msg = Error msg in
    match e.azione with
    | Incasso { ordine = id; venditore = v; lordo } ->
        if not (M.mem v configs) then errore "venditore inesistente"
        else if M.mem id !ordini then errore "ordine già utilizzato"
        else if lordo <= 0L then errore "lordo non positivo"
        else begin
          let c = M.find v configs in
          let maturazione = giorno_piu e.giorno c.maturazione_giorni in
          let svincolo = giorno_piu maturazione c.riserva_giorni in
          let commissione = percentuale lordo c.commissione_bp in
          let netto = sub lordo commissione in
          let s = saldo v in
          salva_saldo { s with attesa = add s.attesa netto };
          salva_ordine { id_ordine = id; venditore_ordine = v; giorno_incasso = e.giorno;
            giorno_maturazione = maturazione; giorno_svincolo = svincolo;
            lordo_residuo = lordo; commissione_corrente = commissione;
            netto_corrente = netto; riserva_corrente = 0L; fase = In_attesa };
          muovi e.giorno v Accredito_incasso netto (Some e.id) (Some id) None;
          Ok ()
        end
    | Reso { ordine = id; lordo } ->
        (match M.find_opt id !ordini with
         | None -> errore "ordine inesistente"
         | Some o when lordo <= 0L || lordo > o.lordo_residuo -> errore "importo reso non valido"
         | Some o ->
             let v = o.venditore_ordine in
             let c = M.find v configs and s = saldo v in
             let residuo = sub o.lordo_residuo lordo in
             let commissione = percentuale residuo c.commissione_bp in
             let netto = sub residuo commissione in
             let riduzione = sub o.netto_corrente netto in
             let nuova_riserva = match o.fase with
               | In_riserva -> percentuale netto c.riserva_bp
               | _ -> 0L in
             let dr = sub o.riserva_corrente nuova_riserva in
             let s' = match o.fase with
               | In_attesa -> { s with attesa = sub s.attesa riduzione }
               | In_riserva -> { s with riserva = sub s.riserva dr;
                   disponibile = sub s.disponibile (sub riduzione dr) }
               | Svincolato -> { s with disponibile = sub s.disponibile riduzione } in
             salva_saldo s';
             salva_ordine { o with lordo_residuo = residuo; commissione_corrente = commissione;
               netto_corrente = netto; riserva_corrente = nuova_riserva };
             (match o.fase with
              | In_attesa -> muovi e.giorno v Reso_attesa (neg riduzione) (Some e.id) (Some id) None
              | In_riserva ->
                  muovi e.giorno v Reso_riserva (neg dr) (Some e.id) (Some id) None;
                  muovi e.giorno v Reso_disponibile (neg (sub riduzione dr)) (Some e.id) (Some id) None
              | Svincolato -> muovi e.giorno v Reso_disponibile (neg riduzione) (Some e.id) (Some id) None);
             Ok ())
    | Richiesta_pagamento { pagamento = id; venditore = v } ->
        if not (M.mem v configs) then errore "venditore inesistente"
        else if M.mem id !pagamenti then errore "pagamento già utilizzato"
        else let s = saldo v and c = M.find v configs in
          if not s.attivo then errore "venditore sospeso"
          else if s.disponibile <= 0L || s.disponibile < c.soglia then errore "disponibile sotto soglia"
          else begin
            let a = s.disponibile in
            salva_saldo { s with disponibile = 0L; impegnato = add s.impegnato a };
            salva_pagamento { id_pagamento = id; venditore_pagamento = v;
              importo_pagamento = a; stato_pagamento = Pendente };
            muovi e.giorno v Impegno_disponibile (neg a) (Some e.id) None (Some id);
            muovi e.giorno v Impegno_pagamento a (Some e.id) None (Some id);
            Ok ()
          end
    | Esito_pagamento { pagamento = id; successo } ->
        (match M.find_opt id !pagamenti with
         | None -> errore "pagamento inesistente"
         | Some p when p.stato_pagamento <> Pendente -> errore "pagamento non pendente"
         | Some p ->
             let v = p.venditore_pagamento and a = p.importo_pagamento in
             let s = saldo v in
             let s' = if successo then { s with impegnato = sub s.impegnato a; pagato = add s.pagato a }
               else { s with impegnato = sub s.impegnato a; disponibile = add s.disponibile a } in
             salva_saldo s';
             salva_pagamento { p with stato_pagamento = if successo then Riuscito else Fallito };
             muovi e.giorno v Esito_impegnato (neg a) (Some e.id) None (Some id);
             muovi e.giorno v (if successo then Esito_pagato else Esito_disponibile) a (Some e.id) None (Some id);
             Ok ())
    | Sospensione { venditore = v } | Riattivazione { venditore = v } ->
        (match M.find_opt v !saldi with
         | None -> errore "venditore inesistente"
         | Some s ->
             let attivo = match e.azione with Riattivazione _ -> true | _ -> false in
             if s.attivo = attivo then errore "stato già in vigore"
             else begin
               salva_saldo { s with attivo };
               muovi e.giorno v Cambio_stato 0L (Some e.id) None None;
               Ok ()
             end)
  in
  List.iter (fun e ->
    scadenze e.giorno;
    (match applica e with Ok () -> () | Error messaggio ->
      errori := { evento_errore = e.id; messaggio } :: !errori);
    scadenze e.giorno;
    rendiconti := { evento_rendiconto = e.id; giorno_rendiconto = e.giorno;
                    saldi_rendiconto = List.map snd (M.bindings !saldi) } :: !rendiconti
  ) eventi;
  { stato_finale = { saldi = List.map snd (M.bindings !saldi);
                     ordini = List.map snd (M.bindings !ordini);
                     pagamenti = List.map snd (M.bindings !pagamenti) };
    rendiconti = List.rev !rendiconti; movimenti = List.rev !movimenti;
    errori = List.rev !errori }
