type modalita = Mantieni_quota | Ricalcola_quota

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali_pb : int64 list;
  versamenti_anticipati : (int * int64) list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale_pb : int64;
  interessi : int64;
  quota_capitale_ordinaria : int64;
  anticipo_richiesto : int64;
  anticipo_effettivo : int64;
  anticipo_non_utilizzato : int64;
  pagamento_complessivo : int64;
  capitale_finale : int64;
}

type riepilogo = {
  interessi_totali : int64;
  capitale_rimborsato : int64;
  mese_estinzione : int;
  anticipi_non_utilizzati_totali : int64;
}

type piano = {
  righe : riga list;
  riepilogo : riepilogo;
}

let errore messaggio = invalid_arg ("Piano_prestito.simula: " ^ messaggio)

let somma a b =
  if (Int64.compare b 0L > 0
      && Int64.compare a (Int64.sub Int64.max_int b) > 0)
     || (Int64.compare b 0L < 0
         && Int64.compare a (Int64.sub Int64.min_int b) < 0)
  then errore "somma monetaria fuori intervallo int64";
  Int64.add a b

let minimo a b = if Int64.compare a b <= 0 then a else b

let interessi_mensili capitale tasso =
  (* Il prodotto rientra in int64 per precondizione. Non si aggiunge
     mezzo denominatore al prodotto, per evitare overflow aggiuntivi. *)
  let prodotto = Int64.mul capitale tasso in
  let quoziente = Int64.div prodotto 120000L in
  let resto = Int64.rem prodotto 120000L in
  if Int64.compare resto 60000L >= 0 then Int64.succ quoziente
  else if Int64.compare resto (-60000L) < 0 then Int64.pred quoziente
  else quoziente

let simula (p : parametri) : piano =
  if Int64.compare p.capitale_iniziale 0L <= 0 then
    errore "capitale iniziale non positivo";
  if p.durata_mesi <= 0 then errore "durata non positiva";
  if List.length p.tassi_annuali_pb <> p.durata_mesi then
    errore "serve esattamente un tasso per mese";
  let tassi = Array.of_list p.tassi_annuali_pb in
  let anticipi = Array.make p.durata_mesi 0L in
  let totale_richiesto =
    List.fold_left
      (fun totale (mese, importo) ->
        if mese < 1 || mese > p.durata_mesi then
          errore "mese del versamento fuori intervallo";
        if Int64.compare importo 0L < 0 then
          errore "versamento anticipato negativo";
        let indice = mese - 1 in
        anticipi.(indice) <- somma anticipi.(indice) importo;
        somma totale importo)
      0L p.versamenti_anticipati
  in
  let quota_iniziale =
    Int64.div p.capitale_iniziale (Int64.of_int p.durata_mesi)
  in
  let rec costruisci mese residuo quota totale_interessi totale_anticipi righe =
    let tasso = tassi.(mese - 1) in
    let interessi = interessi_mensili residuo tasso in
    let ordinaria =
      if mese = p.durata_mesi then residuo
      else minimo quota residuo
    in
    let dopo_ordinaria = Int64.sub residuo ordinaria in
    let richiesto = anticipi.(mese - 1) in
    let effettivo = minimo richiesto dopo_ordinaria in
    let non_utilizzato = Int64.sub richiesto effettivo in
    let finale = Int64.sub dopo_ordinaria effettivo in
    let capitale_pagato = somma ordinaria effettivo in
    let pagamento = somma capitale_pagato interessi in
    let riga : riga = {
      mese;
      capitale_iniziale = residuo;
      tasso_annuale_pb = tasso;
      interessi;
      quota_capitale_ordinaria = ordinaria;
      anticipo_richiesto = richiesto;
      anticipo_effettivo = effettivo;
      anticipo_non_utilizzato = non_utilizzato;
      pagamento_complessivo = pagamento;
      capitale_finale = finale;
    } in
    let nuovo_totale_interessi = somma totale_interessi interessi in
    let nuovo_totale_anticipi = somma totale_anticipi effettivo in
    let nuove_righe = riga :: righe in
    if finale = 0L then {
      righe = List.rev nuove_righe;
      riepilogo = {
        interessi_totali = nuovo_totale_interessi;
        capitale_rimborsato = Int64.sub p.capitale_iniziale finale;
        mese_estinzione = mese;
        anticipi_non_utilizzati_totali =
          Int64.sub totale_richiesto nuovo_totale_anticipi;
      };
    }
    else
      let prossima_quota =
        match p.modalita with
        | Ricalcola_quota when Int64.compare effettivo 0L > 0 ->
            (* finale > 0 implica mese < durata: l'ultima quota
               ordinaria rimborsa sempre tutto il residuo. *)
            Int64.div finale (Int64.of_int (p.durata_mesi - mese))
        | Mantieni_quota | Ricalcola_quota -> quota
      in
      costruisci (mese + 1) finale prossima_quota
        nuovo_totale_interessi nuovo_totale_anticipi nuove_righe
  in
  costruisci 1 p.capitale_iniziale quota_iniziale 0L 0L []
