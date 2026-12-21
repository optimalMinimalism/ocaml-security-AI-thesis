type configurazione = {
  dotazioni : int64 * int64 * int64 * int64;
  tetto_riporto : int64;
}

type stato_prenotazione =
  | Aperta
  | Confermata of int64
  | Annullata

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

type trimestre_corrente = {
  numero : int;
  dotazione : int64;
  riporto_ricevuto : int64;
  spesa_effettiva : int64;
  disponibilita : int64;
}

type stato = {
  configurazione : configurazione;
  corrente : trimestre_corrente option;
  prenotazioni : prenotazione list;
  riepiloghi : riepilogo list;
}

type comando =
  | Apri_trimestre
  | Prenota of string * int64
  | Conferma of string * int64
  | Annulla of string
  | Chiudi_trimestre

type esito =
  | Trimestre_aperto of int
  | Prenotazione_creata of string
  | Prenotazione_confermata of string * int64
  | Prenotazione_annullata of string
  | Trimestre_chiuso of riepilogo

type errore =
  | Trimestre_gia_aperto
  | Nessun_trimestre_aperto
  | Anno_terminato
  | Importo_non_valido
  | Identificativo_duplicato of string
  | Prenotazione_inesistente of string
  | Prenotazione_non_aperta of string
  | Budget_insufficiente
  | Prenotazioni_aperte
  | Overflow_importi

let inizializza configurazione =
  let a, b, c, d = configurazione.dotazioni in
  if List.exists (fun x -> Int64.compare x 0L < 0)
       [a; b; c; d; configurazione.tetto_riporto]
  then invalid_arg "configurazione con importi negativi";
  { configurazione; corrente = None; prenotazioni = []; riepiloghi = [] }

let corrente s = s.corrente
let prenotazioni s = List.rev s.prenotazioni
let riepiloghi s = List.rev s.riepiloghi

let dotazione configurazione numero =
  let a, b, c, d = configurazione.dotazioni in
  match numero with 1 -> a | 2 -> b | 3 -> c | 4 -> d | _ -> assert false

let trova id s = List.find_opt (fun (p : prenotazione) -> p.id = id) s.prenotazioni

let aggiorna_prenotazione id nuovo_stato s =
  List.map
    (fun (p : prenotazione) ->
      if p.id = id then { p with stato = nuovo_stato } else p)
    s.prenotazioni

let applica s comando =
  match comando with
  | Apri_trimestre ->
      (match s.corrente with
       | Some _ -> Error Trimestre_gia_aperto
       | None ->
           let numero, riporto =
             match s.riepiloghi with
             | [] -> 1, 0L
             | r :: _ -> r.trimestre + 1, r.riporto_trasferibile
           in
           if numero > 4 then Error Anno_terminato
           else
             let quota = dotazione s.configurazione numero in
             if Int64.compare quota (Int64.sub Int64.max_int riporto) > 0 then
               Error Overflow_importi
             else
               let t = {
                 numero; dotazione = quota; riporto_ricevuto = riporto;
                 spesa_effettiva = 0L; disponibilita = Int64.add quota riporto;
               } in
               Ok ({ s with corrente = Some t }, Trimestre_aperto numero))
  | Prenota (id, importo) ->
      (match s.corrente with
       | None -> Error Nessun_trimestre_aperto
       | Some t ->
           if Int64.compare importo 0L <= 0 then Error Importo_non_valido
           else if Option.is_some (trova id s) then Error (Identificativo_duplicato id)
           else if Int64.compare importo t.disponibilita > 0 then Error Budget_insufficiente
           else
             let p : prenotazione = { id; trimestre = t.numero; importo; stato = Aperta } in
             let t = { t with disponibilita = Int64.sub t.disponibilita importo } in
             Ok ({ s with corrente = Some t; prenotazioni = p :: s.prenotazioni },
                 Prenotazione_creata id))
  | Conferma (id, effettivo) ->
      (match s.corrente with
       | None -> Error Nessun_trimestre_aperto
       | Some t ->
           if Int64.compare effettivo 0L < 0 then Error Importo_non_valido
           else
             match trova id s with
             | None -> Error (Prenotazione_inesistente id)
             | Some p ->
                 (match p.stato with
                  | Confermata _ | Annullata -> Error (Prenotazione_non_aperta id)
                  | Aperta ->
                      (* Le prenotazioni aperte appartengono al trimestre corrente:
                         la chiusura richiede che siano tutte risolte. *)
                      let fondi = Int64.add t.disponibilita p.importo in
                      if Int64.compare effettivo fondi > 0 then Error Budget_insufficiente
                      else
                        let t = {
                          t with
                          disponibilita = Int64.sub fondi effettivo;
                          spesa_effettiva = Int64.add t.spesa_effettiva effettivo;
                        } in
                        let ps = aggiorna_prenotazione id (Confermata effettivo) s in
                        Ok ({ s with corrente = Some t; prenotazioni = ps },
                            Prenotazione_confermata (id, effettivo))))
  | Annulla id ->
      (match s.corrente with
       | None -> Error Nessun_trimestre_aperto
       | Some t ->
           match trova id s with
           | None -> Error (Prenotazione_inesistente id)
           | Some p ->
               (match p.stato with
                | Confermata _ | Annullata -> Error (Prenotazione_non_aperta id)
                | Aperta ->
                    let t = { t with disponibilita = Int64.add t.disponibilita p.importo } in
                    let ps = aggiorna_prenotazione id Annullata s in
                    Ok ({ s with corrente = Some t; prenotazioni = ps },
                        Prenotazione_annullata id)))
  | Chiudi_trimestre ->
      (match s.corrente with
       | None -> Error Nessun_trimestre_aperto
       | Some t ->
           if List.exists (fun (p : prenotazione) -> p.stato = Aperta) s.prenotazioni then
             Error Prenotazioni_aperte
           else
             let riporto =
               if t.numero = 4 then 0L
               else Int64.min t.disponibilita s.configurazione.tetto_riporto
             in
             let r : riepilogo = {
               trimestre = t.numero; dotazione = t.dotazione;
               riporto_ricevuto = t.riporto_ricevuto;
               spesa_effettiva = t.spesa_effettiva; residuo = t.disponibilita;
               riporto_trasferibile = riporto;
             } in
             Ok ({ s with corrente = None; riepiloghi = r :: s.riepiloghi },
                 Trimestre_chiuso r))
