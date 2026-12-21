type modalita = Mantieni_quota | Ricalcola_quota

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali : int64 list;
  versamenti_anticipati : (int * int64) list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale : int64;
  interessi : int64;
  quota_capitale : int64;
  versamento_effettivo : int64;
  versamento_non_utilizzato : int64;
  pagamento_complessivo : int64;
  capitale_finale : int64;
}

type riepilogo = {
  interessi_totali : int64;
  capitale_rimborsato : int64;
  mese_estinzione : int;
  versamenti_non_utilizzati : int64;
}

type piano = { righe : riga list; riepilogo : riepilogo }

let somma a b =
  if Int64.compare a (Int64.sub Int64.max_int b) > 0 then
    invalid_arg "Somma fuori dall'intervallo int64";
  Int64.add a b

let simula (p : parametri) =
  if p.capitale_iniziale <= 0L || p.durata_mesi <= 0 then
    invalid_arg "Capitale e durata devono essere positivi";
  if List.length p.tassi_annuali <> p.durata_mesi ||
     List.exists (fun t -> t < 0L) p.tassi_annuali then
    invalid_arg "Serve un tasso non negativo per ogni mese";
  let versamenti = Hashtbl.create 16 in
  List.iter (fun (mese, importo) ->
    if mese < 1 || mese > p.durata_mesi || importo < 0L then
      invalid_arg "Versamento anticipato non valido";
    let precedente = match Hashtbl.find_opt versamenti mese with
      | Some x -> x | None -> 0L in
    Hashtbl.replace versamenti mese (somma precedente importo)
  ) p.versamenti_anticipati;
  let quota_iniziale = Int64.div p.capitale_iniziale (Int64.of_int p.durata_mesi) in
  let rec ciclo mese capitale quota tassi righe interessi_totali non_utilizzati =
    match tassi with
    | [] -> assert false
    | tasso :: successivi ->
        if tasso <> 0L && capitale > Int64.div Int64.max_int tasso then
          invalid_arg "Prodotto capitale per tasso fuori dall'intervallo int64";
        let prodotto = Int64.mul capitale tasso in
        let base = Int64.div prodotto 120000L in
        let resto = Int64.rem prodotto 120000L in
        let interessi = if resto >= 60000L then somma base 1L else base in
        let ordinaria = if mese = p.durata_mesi then capitale else Int64.min quota capitale in
        let dopo_ordinaria = Int64.sub capitale ordinaria in
        let richiesto = match Hashtbl.find_opt versamenti mese with
          | Some x -> x | None -> 0L in
        let effettivo = Int64.min richiesto dopo_ordinaria in
        let inutilizzato = Int64.sub richiesto effettivo in
        let finale = Int64.sub dopo_ordinaria effettivo in
        let pagamento = somma interessi (somma ordinaria effettivo) in
        let riga = { mese; capitale_iniziale = capitale; tasso_annuale = tasso;
          interessi; quota_capitale = ordinaria; versamento_effettivo = effettivo;
          versamento_non_utilizzato = inutilizzato; pagamento_complessivo = pagamento;
          capitale_finale = finale } in
        let interessi_totali = somma interessi_totali interessi in
        let non_utilizzati = somma non_utilizzati inutilizzato in
        if finale = 0L then
          let non_utilizzati = Hashtbl.fold (fun m importo totale ->
            if m > mese then somma totale importo else totale
          ) versamenti non_utilizzati in
          { righe = List.rev (riga :: righe);
            riepilogo = { interessi_totali; capitale_rimborsato = p.capitale_iniziale;
              mese_estinzione = mese; versamenti_non_utilizzati = non_utilizzati } }
        else
          let quota_successiva = match p.modalita with
            | Ricalcola_quota when effettivo > 0L ->
                Int64.div finale (Int64.of_int (p.durata_mesi - mese))
            | _ -> quota in
          ciclo (mese + 1) finale quota_successiva successivi (riga :: righe)
            interessi_totali non_utilizzati
  in
  ciclo 1 p.capitale_iniziale quota_iniziale p.tassi_annuali [] 0L 0L
