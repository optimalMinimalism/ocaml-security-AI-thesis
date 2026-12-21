type tipo_movimento = Vendita | Reso

type movimento = {
  mese : string;
  venditore : string;
  tipo : tipo_movimento;
  importo : int64;
}

type scaglione = {
  limite_superiore : int64 option;
  aliquota_punti_base : int64;
}

type venditore = {
  identificativo : string;
  soglia_premio : int64;
  premio_fisso : int64;
  tetto_mensile : int64 option;
}

type contributo = {
  base_imponibile : int64;
  provvigione : int64;
}

type prospetto = {
  identificativo_venditore : string;
  fatturato_netto : int64;
  contributi : contributo list;
  premio_maturato : int64;
  riduzione_tetto : int64;
  provvigione_finale : int64;
}

let mese_valido s =
  let cifra c = c >= '0' && c <= '9' in
  String.length s = 7
  && s.[4] = '-'
  && cifra s.[0] && cifra s.[1] && cifra s.[2] && cifra s.[3]
  && cifra s.[5] && cifra s.[6]
  && let m = (Char.code s.[5] - Char.code '0') * 10
             + Char.code s.[6] - Char.code '0' in
     m >= 1 && m <= 12

let verifica_scaglioni scaglioni =
  let rec verifica precedente = function
    | [] -> invalid_arg "scaglioni: manca lo scaglione illimitato"
    | [s] ->
        if Int64.compare s.aliquota_punti_base 0L < 0 then
          invalid_arg "scaglioni: aliquota negativa";
        if s.limite_superiore <> None then
          invalid_arg "scaglioni: l'ultimo limite deve essere assente"
    | s :: resto ->
        if Int64.compare s.aliquota_punti_base 0L < 0 then
          invalid_arg "scaglioni: aliquota negativa";
        match s.limite_superiore with
        | None -> invalid_arg "scaglioni: limite assente prima dell'ultimo"
        | Some limite ->
            if Int64.compare limite precedente <= 0 then
              invalid_arg "scaglioni: limiti non strettamente crescenti";
            verifica limite resto
  in
  verifica 0L scaglioni

let calcola ~mese ~movimenti ~scaglioni ~venditori =
  if not (mese_valido mese) then invalid_arg "mese non valido";
  verifica_scaglioni scaglioni;
  let saldi = Hashtbl.create (List.length venditori) in
  List.iter (fun v ->
    if Hashtbl.mem saldi v.identificativo then
      invalid_arg "identificativo venditore duplicato";
    if Int64.compare v.soglia_premio 0L < 0
       || Int64.compare v.premio_fisso 0L < 0
       || (match v.tetto_mensile with Some t -> Int64.compare t 0L < 0 | None -> false)
    then invalid_arg "parametri venditore negativi";
    Hashtbl.add saldi v.identificativo 0L
  ) venditori;
  List.iter (fun m ->
    if not (mese_valido m.mese) then invalid_arg "mese movimento non valido";
    if Int64.compare m.importo 0L <= 0 then invalid_arg "importo movimento non positivo";
    if not (Hashtbl.mem saldi m.venditore) then invalid_arg "venditore movimento sconosciuto";
    if m.mese = mese then begin
      let saldo = Hashtbl.find saldi m.venditore in
      let saldo = match m.tipo with
        | Vendita -> Int64.add saldo m.importo
        | Reso -> Int64.sub saldo m.importo
      in
      Hashtbl.replace saldi m.venditore saldo
    end
  ) movimenti;
  let prospetto v =
    let netto = Int64.max 0L (Hashtbl.find saldi v.identificativo) in
    let rec contributi precedente = function
      | [] -> []
      | s :: resto ->
          let fino_a = match s.limite_superiore with
            | None -> netto
            | Some limite -> Int64.min netto limite
          in
          let base = Int64.max 0L (Int64.sub fino_a precedente) in
          let prodotto = Int64.mul base s.aliquota_punti_base in
          let quoziente = Int64.div prodotto 10000L in
          let resto_prodotto = Int64.rem prodotto 10000L in
          let provvigione =
            if Int64.compare resto_prodotto 5000L >= 0
            then Int64.succ quoziente else quoziente
          in
          let prossimo = match s.limite_superiore with
            | None -> precedente
            | Some limite -> limite
          in
          { base_imponibile = base; provvigione } :: contributi prossimo resto
    in
    let contributi = contributi 0L scaglioni in
    let totale_scaglioni = List.fold_left
      (fun somma c -> Int64.add somma c.provvigione) 0L contributi in
    let premio = if Int64.compare netto v.soglia_premio >= 0
      then v.premio_fisso else 0L in
    let totale = Int64.add totale_scaglioni premio in
    let finale = match v.tetto_mensile with
      | None -> totale
      | Some tetto -> Int64.min totale tetto
    in
    { identificativo_venditore = v.identificativo;
      fatturato_netto = netto;
      contributi;
      premio_maturato = premio;
      riduzione_tetto = Int64.sub totale finale;
      provvigione_finale = finale }
  in
  List.map prospetto venditori
  |> List.sort (fun a b -> String.compare a.identificativo_venditore b.identificativo_venditore)
