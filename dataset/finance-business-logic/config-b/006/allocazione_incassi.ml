type fattura = {
  id_fattura : string;
  cliente : string;
  scadenza : int;
  residuo : int64;
}

type incasso = {
  id_incasso : string;
  cliente : string;
  importo : int64;
}

type credito = {
  cliente : string;
  importo : int64;
}

type sorgente = Credito_iniziale | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  id_fattura : string;
  cliente : string;
  importo : int64;
}

type totale_cliente = {
  cliente : string;
  applicato : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti : credito list;
  totali_applicati : totale_cliente list;
}

module StringMap = Map.Make (String)
module StringSet = Set.Make (String)

type stato_fattura = {
  originale : fattura;
  mutable residuo_corrente : int64;
}

let esegui (fatture : fattura list) (incassi : incasso list)
    (crediti_iniziali : credito list) =
  let clienti = ref StringSet.empty in
  let aggiungi_cliente cliente = clienti := StringSet.add cliente !clienti in
  let ids_fatture = ref StringSet.empty in
  let per_cliente = ref StringMap.empty in
  let stati =
    List.map
      (fun (f : fattura) ->
        if StringSet.mem f.id_fattura !ids_fatture then
          invalid_arg "identificativo fattura duplicato";
        if Int64.compare f.residuo 0L <= 0 then
          invalid_arg "residuo fattura non positivo";
        ids_fatture := StringSet.add f.id_fattura !ids_fatture;
        aggiungi_cliente f.cliente;
        let stato = { originale = f; residuo_corrente = f.residuo } in
        let precedenti =
          match StringMap.find_opt f.cliente !per_cliente with
          | None -> []
          | Some xs -> xs
        in
        per_cliente := StringMap.add f.cliente (stato :: precedenti) !per_cliente;
        stato)
      fatture
  in
  let confronta_stati a b =
    let c = Int.compare a.originale.scadenza b.originale.scadenza in
    if c <> 0 then c
    else String.compare a.originale.id_fattura b.originale.id_fattura
  in
  per_cliente := StringMap.map (List.sort confronta_stati) !per_cliente;
  let ids_incassi = ref StringSet.empty in
  List.iter
    (fun (i : incasso) ->
      if StringSet.mem i.id_incasso !ids_incassi then
        invalid_arg "identificativo incasso duplicato";
      if Int64.compare i.importo 0L <= 0 then
        invalid_arg "importo incasso non positivo";
      ids_incassi := StringSet.add i.id_incasso !ids_incassi;
      aggiungi_cliente i.cliente)
    incassi;
  let crediti = ref StringMap.empty in
  List.iter
    (fun (c : credito) ->
      if StringMap.mem c.cliente !crediti then
        invalid_arg "cliente duplicato nei crediti iniziali";
      if Int64.compare c.importo 0L < 0 then
        invalid_arg "credito iniziale negativo";
      crediti := StringMap.add c.cliente c.importo !crediti;
      aggiungi_cliente c.cliente)
    crediti_iniziali;
  let totali = ref StringMap.empty in
  let assegnazioni = ref [] in
  let valore m cliente =
    match StringMap.find_opt cliente m with None -> 0L | Some x -> x
  in
  let applica cliente sorgente importo =
    let disponibili = ref importo in
    let rec visita = function
      | [] -> []
      | restanti when !disponibili = 0L -> restanti
      | stato :: restanti ->
          let applicato = Int64.min !disponibili stato.residuo_corrente in
          stato.residuo_corrente <- Int64.sub stato.residuo_corrente applicato;
          disponibili := Int64.sub !disponibili applicato;
          assegnazioni :=
            { sorgente; id_fattura = stato.originale.id_fattura; cliente; importo = applicato }
            :: !assegnazioni;
          let precedente = valore !totali cliente in
          totali := StringMap.add cliente (Int64.add precedente applicato) !totali;
          if stato.residuo_corrente = 0L then visita restanti
          else stato :: restanti
    in
    let aperte =
      match StringMap.find_opt cliente !per_cliente with
      | None -> []
      | Some xs -> xs
    in
    per_cliente := StringMap.add cliente (visita aperte) !per_cliente;
    !disponibili
  in
  StringMap.iter
    (fun cliente importo ->
      let residuo = applica cliente Credito_iniziale importo in
      crediti := StringMap.add cliente residuo !crediti)
    !crediti;
  List.iter
    (fun (i : incasso) ->
      let residuo = applica i.cliente (Incasso i.id_incasso) i.importo in
      let precedente = valore !crediti i.cliente in
      crediti := StringMap.add i.cliente (Int64.add precedente residuo) !crediti)
    incassi;
  let fatture_aggiornate =
    List.map
      (fun stato -> { stato.originale with residuo = stato.residuo_corrente })
      stati
    |> List.sort (fun a b -> String.compare a.id_fattura b.id_fattura)
  in
  let clienti_ordinati = StringSet.elements !clienti in
  let crediti_finali : credito list =
    List.map (fun cliente -> { cliente; importo = valore !crediti cliente }) clienti_ordinati
  in
  let totali_applicati : totale_cliente list =
    List.map (fun cliente -> { cliente; applicato = valore !totali cliente }) clienti_ordinati
  in
  { assegnazioni = List.rev !assegnazioni;
    fatture = fatture_aggiornate;
    crediti = crediti_finali;
    totali_applicati }
