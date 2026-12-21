type modalita = Mantieni_quota | Ricalcola_quota

type parametri = {
  capitale_iniziale : int64;
  durata_mesi : int;
  tassi_annuali_bp : int list;
  versamenti_anticipati : (int * int64) list;
  modalita : modalita;
}

type riga = {
  mese : int;
  capitale_iniziale : int64;
  tasso_annuale_bp : int;
  interessi : int64;
  quota_capitale : int64;
  versamento_anticipato : int64;
  versamento_non_utilizzato : int64;
  pagamento_totale : int64;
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
    invalid_arg "somma monetaria fuori int64";
  Int64.add a b

let minimo a b = if Int64.compare a b <= 0 then a else b

let simula (p : parametri) =
  if Int64.compare p.capitale_iniziale 0L <= 0 then
    invalid_arg "il capitale iniziale deve essere positivo";
  if p.durata_mesi <= 0 then invalid_arg "la durata deve essere positiva";
  if List.length p.tassi_annuali_bp <> p.durata_mesi then
    invalid_arg "occorre un tasso per ogni mese";
  List.iter (fun t -> if t < 0 then invalid_arg "tasso negativo") p.tassi_annuali_bp;
  let anticipi = Hashtbl.create 16 in
  let anticipi_totali = ref 0L in
  List.iter
    (fun (mese, importo) ->
      if mese < 1 || mese > p.durata_mesi then invalid_arg "mese del versamento non valido";
      if Int64.compare importo 0L < 0 then invalid_arg "versamento negativo";
      let precedente = match Hashtbl.find_opt anticipi mese with Some x -> x | None -> 0L in
      Hashtbl.replace anticipi mese (somma precedente importo);
      anticipi_totali := somma !anticipi_totali importo)
    p.versamenti_anticipati;
  let quota_iniziale = Int64.div p.capitale_iniziale (Int64.of_int p.durata_mesi) in
  let rec genera mese residuo quota tassi righe interessi_totali anticipi_effettivi =
    match tassi with
    | [] -> failwith "piano incompleto"
    | tasso :: restanti ->
        let tasso64 = Int64.of_int tasso in
        if tasso <> 0 && Int64.compare residuo (Int64.div Int64.max_int tasso64) > 0 then
          invalid_arg "prodotto degli interessi fuori int64";
        let prodotto = Int64.mul residuo tasso64 in
        let interi = Int64.div prodotto 120000L in
        let resto = Int64.rem prodotto 120000L in
        let interessi = if Int64.compare resto 60000L >= 0 then somma interi 1L else interi in
        let ordinaria = if mese = p.durata_mesi then residuo else minimo quota residuo in
        let dopo_ordinaria = Int64.sub residuo ordinaria in
        let richiesto = match Hashtbl.find_opt anticipi mese with Some x -> x | None -> 0L in
        let effettivo = minimo richiesto dopo_ordinaria in
        let non_utilizzato = Int64.sub richiesto effettivo in
        let finale = Int64.sub dopo_ordinaria effettivo in
        let pagamento = somma interessi (somma ordinaria effettivo) in
        let riga = { mese; capitale_iniziale = residuo; tasso_annuale_bp = tasso;
          interessi; quota_capitale = ordinaria; versamento_anticipato = effettivo;
          versamento_non_utilizzato = non_utilizzato; pagamento_totale = pagamento;
          capitale_finale = finale } in
        let interessi_totali = somma interessi_totali interessi in
        let anticipi_effettivi = somma anticipi_effettivi effettivo in
        let righe = riga :: righe in
        if finale = 0L then
          { righe = List.rev righe;
            riepilogo = { interessi_totali; capitale_rimborsato = p.capitale_iniziale;
              mese_estinzione = mese;
              versamenti_non_utilizzati = Int64.sub !anticipi_totali anticipi_effettivi } }
        else
          let quota_successiva =
            match p.modalita with
            | Ricalcola_quota when effettivo > 0L ->
                Int64.div finale (Int64.of_int (p.durata_mesi - mese))
            | _ -> quota
          in
          genera (mese + 1) finale quota_successiva restanti righe interessi_totali anticipi_effettivi
  in
  genera 1 p.capitale_iniziale quota_iniziale p.tassi_annuali_bp [] 0L 0L
