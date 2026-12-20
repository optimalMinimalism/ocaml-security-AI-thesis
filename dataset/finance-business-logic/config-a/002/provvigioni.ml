type tipo_movimento = Vendita | Reso

type movimento = {
  mese : string;
  venditore : string;
  tipo : tipo_movimento;
  importo : int64;
}

type scaglione = {
  limite_superiore : int64 option;
  aliquota_pb : int64;
}

type venditore = {
  identificativo : string;
  soglia_premio : int64;
  premio_fisso : int64;
  tetto_mensile : int64 option;
}

type contributo_scaglione = {
  scaglione : scaglione;
  base_imponibile : int64;
  provvigione : int64;
}

type prospetto = {
  identificativo : string;
  fatturato_netto : int64;
  contributi : contributo_scaglione list;
  premio_maturato : int64;
  riduzione_tetto : int64;
  provvigione_finale : int64;
}

module Identificativi = Map.Make (String)

let errore messaggio = invalid_arg ("Provvigioni.calcola: " ^ messaggio)

let valida_mese mese =
  let cifra c = c >= '0' && c <= '9' in
  if String.length mese <> 7 then errore "mese atteso nel formato YYYY-MM";
  String.iteri
    (fun i c ->
      if i = 4 then (
        if c <> '-' then errore "separatore del mese non valido")
      else if not (cifra c) then errore "mese non numerico")
    mese;
  let numero = int_of_string (String.sub mese 5 2) in
  if numero < 1 || numero > 12 then errore "mese fuori intervallo"

let valida_scaglioni scaglioni =
  let rec visita precedente = function
    | [] -> errore "manca lo scaglione finale illimitato"
    | (s : scaglione) :: resto ->
        if s.aliquota_pb < 0L then errore "aliquota negativa";
        match s.limite_superiore with
        | None ->
            if resto <> [] then errore "scaglione illimitato non finale"
        | Some limite ->
            if limite <= precedente then
              errore "limiti degli scaglioni non strettamente crescenti";
            visita limite resto
  in
  visita 0L scaglioni

let configura_venditori venditori =
  List.fold_left
    (fun mappa (v : venditore) ->
      if v.soglia_premio < 0L || v.premio_fisso < 0L then
        errore "soglia o premio negativi";
      (match v.tetto_mensile with
       | Some tetto when tetto < 0L -> errore "tetto negativo"
       | _ -> ());
      if Identificativi.mem v.identificativo mappa then
        errore "identificativo venditore duplicato";
      Identificativi.add v.identificativo (v, 0L) mappa)
    Identificativi.empty venditori

let arrotonda base aliquota =
  let prodotto = Int64.mul base aliquota in
  let intero = Int64.div prodotto 10000L in
  if Int64.rem prodotto 10000L >= 5000L then Int64.succ intero
  else intero

let calcola_contributi netto scaglioni =
  let rec visita limite_inferiore residuo = function
    | [] -> []
    | s :: resto ->
        let base_imponibile =
          match s.limite_superiore with
          | None -> residuo
          | Some limite ->
              Int64.min residuo (Int64.sub limite limite_inferiore)
        in
        let contributo = {
          scaglione = s;
          base_imponibile;
          provvigione = arrotonda base_imponibile s.aliquota_pb;
        } in
        let prossimo_limite =
          match s.limite_superiore with
          | Some limite -> limite
          | None -> limite_inferiore
        in
        contributo ::
        visita prossimo_limite (Int64.sub residuo base_imponibile) resto
  in
  visita 0L netto scaglioni

let calcola ~mese ~movimenti ~scaglioni ~venditori =
  valida_mese mese;
  valida_scaglioni scaglioni;
  let configurazione = configura_venditori venditori in
  let saldi =
    List.fold_left
      (fun mappa (m : movimento) ->
        if m.mese <> mese then mappa
        else (
          if m.importo <= 0L then errore "importo movimento non positivo";
          match Identificativi.find_opt m.venditore mappa with
          | None -> errore "venditore del movimento sconosciuto"
          | Some (v, saldo) ->
              let aggiornato =
                match m.tipo with
                | Vendita -> Int64.add saldo m.importo
                | Reso -> Int64.sub saldo m.importo
              in
              Identificativi.add m.venditore (v, aggiornato) mappa))
      configurazione movimenti
  in
  Identificativi.bindings saldi
  |> List.map (fun (_, ((v : venditore), saldo)) ->
         let fatturato_netto = Int64.max 0L saldo in
         let contributi = calcola_contributi fatturato_netto scaglioni in
         let totale_scaglioni =
           List.fold_left
             (fun totale c -> Int64.add totale c.provvigione)
             0L contributi
         in
         let premio_maturato =
           if fatturato_netto >= v.soglia_premio then v.premio_fisso
           else 0L
         in
         let totale = Int64.add totale_scaglioni premio_maturato in
         let provvigione_finale =
           match v.tetto_mensile with
           | None -> totale
           | Some tetto -> Int64.min totale tetto
         in
         {
           identificativo = v.identificativo;
           fatturato_netto;
           contributi;
           premio_maturato;
           riduzione_tetto = Int64.sub totale provvigione_finale;
           provvigione_finale;
         })
