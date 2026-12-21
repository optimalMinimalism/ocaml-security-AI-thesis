type modalita = Mantieni_quota | Ricalcola_quota

type versamento = {
  mese : int;
  importo : int64;
}

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali : int64 list;
  versamenti_anticipati : versamento list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale : int64;
  interessi : int64;
  quota_capitale_ordinaria : int64;
  versamento_anticipato_richiesto : int64;
  versamento_anticipato_effettivo : int64;
  versamento_anticipato_non_utilizzato : int64;
  pagamento_complessivo : int64;
  capitale_finale : int64;
}

type riepilogo = {
  interessi_totali : int64;
  capitale_rimborsato : int64;
  mese_estinzione : int;
  versamenti_anticipati_richiesti : int64;
  versamenti_anticipati_effettivi : int64;
  versamenti_anticipati_non_utilizzati : int64;
}

type piano = {
  righe : riga list;
  riepilogo : riepilogo;
}

let somma a b =
  let c = Int64.add a b in
  if (b > 0L && c < a) || (b < 0L && c > a) then
    invalid_arg "Piano_prestito: somma fuori da int64";
  c

let interessi_mensili capitale tasso =
  (* Il prodotto rientra in int64 per precondizione. Non si aggiunge
     60000 al prodotto, evitando un possibile overflow al limite. *)
  let prodotto = Int64.mul capitale tasso in
  let q = Int64.div prodotto 120000L in
  let r = Int64.rem prodotto 120000L in
  let q, r =
    if r < 0L then Int64.pred q, Int64.add r 120000L else q, r
  in
  if r >= 60000L then Int64.succ q else q

let simula (p : parametri) : piano =
  if p.capitale_iniziale <= 0L then
    invalid_arg "Piano_prestito: capitale iniziale non positivo";
  if p.durata_mesi <= 0 then
    invalid_arg "Piano_prestito: durata non positiva";
  if List.length p.tassi_annuali <> p.durata_mesi then
    invalid_arg "Piano_prestito: serve un tasso per ciascun mese";
  let tassi = Array.of_list p.tassi_annuali in
  let anticipi = Array.make p.durata_mesi 0L in
  let richiesti_totali =
    List.fold_left
      (fun totale (v : versamento) ->
        if v.mese < 1 || v.mese > p.durata_mesi then
          invalid_arg "Piano_prestito: mese del versamento fuori durata";
        if v.importo < 0L then
          invalid_arg "Piano_prestito: versamento negativo";
        let i = v.mese - 1 in
        anticipi.(i) <- somma anticipi.(i) v.importo;
        somma totale v.importo)
      0L p.versamenti_anticipati
  in
  let quota_iniziale =
    Int64.div p.capitale_iniziale (Int64.of_int p.durata_mesi)
  in
  let rec genera indice residuo quota righe totale_interessi totale_anticipi =
    let mese = indice + 1 in
    let tasso = tassi.(indice) in
    let interessi = interessi_mensili residuo tasso in
    let ordinaria =
      if mese = p.durata_mesi then residuo else Int64.min quota residuo
    in
    let dopo_ordinaria = Int64.sub residuo ordinaria in
    let richiesto = anticipi.(indice) in
    let effettivo = Int64.min richiesto dopo_ordinaria in
    let finale = Int64.sub dopo_ordinaria effettivo in
    let capitale_pagato = somma ordinaria effettivo in
    let riga : riga = {
      mese;
      capitale_iniziale = residuo;
      tasso_annuale = tasso;
      interessi;
      quota_capitale_ordinaria = ordinaria;
      versamento_anticipato_richiesto = richiesto;
      versamento_anticipato_effettivo = effettivo;
      versamento_anticipato_non_utilizzato = Int64.sub richiesto effettivo;
      pagamento_complessivo = somma capitale_pagato interessi;
      capitale_finale = finale;
    } in
    let righe = riga :: righe in
    let totale_interessi = somma totale_interessi interessi in
    let totale_anticipi = somma totale_anticipi effettivo in
    if finale = 0L then {
      righe = List.rev righe;
      riepilogo = {
        interessi_totali = totale_interessi;
        capitale_rimborsato = p.capitale_iniziale;
        mese_estinzione = mese;
        versamenti_anticipati_richiesti = richiesti_totali;
        versamenti_anticipati_effettivi = totale_anticipi;
        versamenti_anticipati_non_utilizzati =
          Int64.sub richiesti_totali totale_anticipi;
      };
    } else
      let quota_successiva =
        match p.modalita with
        | Ricalcola_quota when effettivo > 0L ->
            Int64.div finale (Int64.of_int (p.durata_mesi - mese))
        | Mantieni_quota | Ricalcola_quota -> quota
      in
      genera (indice + 1) finale quota_successiva righe
        totale_interessi totale_anticipi
  in
  genera 0 p.capitale_iniziale quota_iniziale [] 0L 0L
