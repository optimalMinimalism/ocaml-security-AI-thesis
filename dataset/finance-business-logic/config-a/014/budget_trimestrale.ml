type configurazione = {
  dotazioni : int64 * int64 * int64 * int64;
  tetto_riporto : int64;
}

type stato_prenotazione = Aperta | Confermata of int64 | Annullata

type prenotazione = {
  id : string;
  trimestre : int;
  importo : int64;
  stato : stato_prenotazione;
}

type riepilogo = {
  trimestre : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  residuo : int64;
  riporto_trasferibile : int64;
}

type corrente = {
  numero : int;
  dotazione : int64;
  riporto : int64;
  disponibile : int64;
  spesa : int64;
}

type stato = {
  config : configurazione;
  valida : bool;
  prossimo : int;
  riporto : int64;
  corrente : corrente option;
  prenotazioni : prenotazione list;
  riepiloghi : riepilogo list;
}

type comando =
  | Apri
  | Prenota of string * int64
  | Conferma of string * int64
  | Annulla of string
  | Chiudi

type esito =
  | Trimestre_aperto of int
  | Prenotazione_creata of string
  | Prenotazione_confermata of string
  | Prenotazione_annullata of string
  | Trimestre_chiuso of riepilogo

type errore =
  | Configurazione_non_valida
  | Importo_non_valido
  | Identificativo_duplicato
  | Prenotazione_inesistente
  | Prenotazione_non_aperta
  | Trimestre_non_aperto
  | Trimestre_gia_aperto
  | Anno_terminato
  | Prenotazioni_aperte
  | Budget_insufficiente
  | Overflow

let inizializza config =
  let a, b, c, d = config.dotazioni in
  let valida = List.for_all (fun x -> Int64.compare x 0L >= 0)
      [a; b; c; d; config.tetto_riporto] in
  { config; valida; prossimo = 1; riporto = 0L; corrente = None;
    prenotazioni = []; riepiloghi = [] }

let disponibilita s = Option.map (fun c -> c.disponibile) s.corrente
let trimestre_corrente s = Option.map (fun c -> c.numero) s.corrente
let prenotazioni s = List.rev s.prenotazioni
let riepiloghi s = List.rev s.riepiloghi

let dotazione config n =
  let a, b, c, d = config.dotazioni in
  match n with 1 -> a | 2 -> b | 3 -> c | 4 -> d | _ -> assert false

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then None
  else Some (Int64.add a b)

let applica s comando =
  if not s.valida then Error Configurazione_non_valida
  else match comando with
  | Apri ->
      (match s.corrente with
       | Some _ -> Error Trimestre_gia_aperto
       | None when s.prossimo > 4 -> Error Anno_terminato
       | None ->
           let dotazione = dotazione s.config s.prossimo in
           match somma dotazione s.riporto with
           | None -> Error Overflow
           | Some disponibile ->
               let c = { numero = s.prossimo; dotazione; riporto = s.riporto;
                         disponibile; spesa = 0L } in
               Ok ({ s with corrente = Some c }, Trimestre_aperto c.numero))
  | Prenota (id, importo) ->
      (match s.corrente with
       | None -> Error Trimestre_non_aperto
       | Some c ->
           if Int64.compare importo 0L <= 0 then Error Importo_non_valido
           else if List.exists (fun p -> p.id = id) s.prenotazioni then
             Error Identificativo_duplicato
           else if Int64.compare importo c.disponibile > 0 then Error Budget_insufficiente
           else
             let p = { id; trimestre = c.numero; importo; stato = Aperta } in
             let c = { c with disponibile = Int64.sub c.disponibile importo } in
             Ok ({ s with corrente = Some c; prenotazioni = p :: s.prenotazioni },
                 Prenotazione_creata id))
  | Conferma (id, effettivo) ->
      (match s.corrente with
       | None -> Error Trimestre_non_aperto
       | Some c ->
           if Int64.compare effettivo 0L < 0 then Error Importo_non_valido
           else match List.find_opt (fun p -> p.id = id) s.prenotazioni with
           | None -> Error Prenotazione_inesistente
           | Some p when p.stato <> Aperta -> Error Prenotazione_non_aperta
           | Some p ->
               let disponibile = Int64.add c.disponibile p.importo in
               if Int64.compare effettivo disponibile > 0 then Error Budget_insufficiente
               else
                 let c = { c with disponibile = Int64.sub disponibile effettivo;
                                  spesa = Int64.add c.spesa effettivo } in
                 let prenotazioni = List.map (fun q ->
                     if q.id = id then { q with stato = Confermata effettivo } else q)
                     s.prenotazioni in
                 Ok ({ s with corrente = Some c; prenotazioni },
                     Prenotazione_confermata id))
  | Annulla id ->
      (match s.corrente with
       | None -> Error Trimestre_non_aperto
       | Some c ->
           match List.find_opt (fun p -> p.id = id) s.prenotazioni with
           | None -> Error Prenotazione_inesistente
           | Some p when p.stato <> Aperta -> Error Prenotazione_non_aperta
           | Some p ->
               let c = { c with disponibile = Int64.add c.disponibile p.importo } in
               let prenotazioni = List.map (fun q ->
                   if q.id = id then { q with stato = Annullata } else q)
                   s.prenotazioni in
               Ok ({ s with corrente = Some c; prenotazioni },
                   Prenotazione_annullata id))
  | Chiudi ->
      (match s.corrente with
       | None -> Error Trimestre_non_aperto
       | Some c ->
           if List.exists (fun p -> p.stato = Aperta) s.prenotazioni then
             Error Prenotazioni_aperte
           else
             let riporto = if c.numero = 4 then 0L
               else Int64.min c.disponibile s.config.tetto_riporto in
             let r = { trimestre = c.numero; dotazione = c.dotazione;
                       riporto_ricevuto = c.riporto; spesa_effettiva = c.spesa;
                       residuo = c.disponibile; riporto_trasferibile = riporto } in
             Ok ({ s with corrente = None; prossimo = c.numero + 1; riporto;
                          riepiloghi = r :: s.riepiloghi }, Trimestre_chiuso r))
