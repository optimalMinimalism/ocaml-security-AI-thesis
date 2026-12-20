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

module Par_id = Map.Make (String)

let erreur message = invalid_arg ("Provvigioni.calcola: " ^ message)

let non_negatif nom valeur =
  if Int64.compare valeur 0L < 0 then erreur (nom ^ " negativo")

let mese_valido mese =
  let cifra i = mese.[i] >= '0' && mese.[i] <= '9' in
  String.length mese = 7
  && mese.[4] = '-'
  && cifra 0 && cifra 1 && cifra 2 && cifra 3
  && cifra 5 && cifra 6
  && let numero = (Char.code mese.[5] - 48) * 10
                  + Char.code mese.[6] - 48 in
     numero >= 1 && numero <= 12

let valida_scaglioni scaglioni =
  let rec visita precedente = function
    | [] -> erreur "manca lo scaglione illimitato finale"
    | (s : scaglione) :: resto ->
        non_negatif "aliquota" s.aliquota_pb;
        match s.limite_superiore with
        | None ->
            if resto <> [] then
              erreur "lo scaglione illimitato deve essere l'ultimo"
        | Some limite ->
            if Int64.compare limite precedente <= 0 then
              erreur "limiti degli scaglioni non strettamente crescenti";
            visita limite resto
  in
  visita 0L scaglioni

(* Il resto evita di aggiungere 5000 al prodotto, mantenendo lo stesso
   arrotondamento meta' verso l'alto senza un'addizione superflua. *)
let arrotonda base aliquota =
  let prodotto = Int64.mul base aliquota in
  let quoziente = Int64.div prodotto 10000L in
  if Int64.compare (Int64.rem prodotto 10000L) 5000L >= 0
  then Int64.succ quoziente
  else quoziente

let calcola_contributi netto scaglioni =
  let rec visita inferiore accumulati totale = function
    | [] -> (List.rev accumulati, totale)
    | (s : scaglione) :: resto ->
        let superiore =
          match s.limite_superiore with
          | None -> netto
          | Some limite -> Int64.min netto limite
        in
        let base = Int64.max 0L (Int64.sub superiore inferiore) in
        let provvigione = arrotonda base s.aliquota_pb in
        let contributo = {
          scaglione = s;
          base_imponibile = base;
          provvigione;
        } in
        let prossimo_inferiore =
          match s.limite_superiore with
          | Some limite -> limite
          | None -> superiore
        in
        visita prossimo_inferiore (contributo :: accumulati)
          (Int64.add totale provvigione) resto
  in
  visita 0L [] 0L scaglioni

let calcola ~mese ~movimenti ~scaglioni ~venditori =
  if not (mese_valido mese) then erreur "mese richiesto non valido";
  valida_scaglioni scaglioni;
  let configurazione =
    List.fold_left
      (fun tabella (v : venditore) ->
        if Par_id.mem v.identificativo tabella then
          erreur ("venditore duplicato: " ^ v.identificativo);
        non_negatif "soglia premio" v.soglia_premio;
        non_negatif "premio fisso" v.premio_fisso;
        Option.iter (non_negatif "tetto mensile") v.tetto_mensile;
        Par_id.add v.identificativo v tabella)
      Par_id.empty venditori
  in
  let saldi_iniziali = Par_id.map (fun _ -> 0L) configurazione in
  let saldi =
    List.fold_left
      (fun tabella (m : movimento) ->
        if m.mese <> mese then tabella
        else begin
          if Int64.compare m.importo 0L <= 0 then
            erreur "importo del movimento non positivo";
          let precedente =
            match Par_id.find_opt m.venditore tabella with
            | Some saldo -> saldo
            | None -> erreur ("venditore sconosciuto: " ^ m.venditore)
          in
          let saldo =
            match m.tipo with
            | Vendita -> Int64.add precedente m.importo
            | Reso -> Int64.sub precedente m.importo
          in
          Par_id.add m.venditore saldo tabella
        end)
      saldi_iniziali movimenti
  in
  Par_id.bindings configurazione
  |> List.map (fun (identificativo, (v : venditore)) ->
       let fatturato_netto =
         Int64.max 0L (Par_id.find identificativo saldi)
       in
       let contributi, totale_scaglioni =
         calcola_contributi fatturato_netto scaglioni
       in
       let premio_maturato =
         if Int64.compare fatturato_netto v.soglia_premio >= 0
         then v.premio_fisso
         else 0L
       in
       let totale = Int64.add totale_scaglioni premio_maturato in
       let provvigione_finale =
         match v.tetto_mensile with
         | None -> totale
         | Some tetto -> Int64.min totale tetto
       in
       {
         identificativo;
         fatturato_netto;
         contributi;
         premio_maturato;
         riduzione_tetto = Int64.sub totale provvigione_finale;
         provvigione_finale;
       })
