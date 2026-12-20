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

type sorgente =
  | Credito_iniziale of string
  | Incasso of string

type assegnazione = {
  sorgente : sorgente;
  id_fattura : string;
  cliente : string;
  importo : int64;
}

type totale_applicato = {
  cliente : string;
  importo : int64;
}

type risultato = {
  assegnazioni : assegnazione list;
  fatture : fattura list;
  crediti_finali : credito list;
  totali_applicati : totale_applicato list;
}

module M = Map.Make (String)
module S = Set.Make (String)

type stato_fattura = {
  originale : fattura;
  mutable restante : int64;
}

type stato_cliente = {
  mutable aperte : stato_fattura list;
  mutable credito : int64;
  mutable applicato : int64;
}

let esegui ~(fatture : fattura list) ~(incassi : incasso list)
    ~(crediti_iniziali : credito list) : risultato =
  let clienti = ref M.empty in
  let cliente nome =
    match M.find_opt nome !clienti with
    | Some stato -> stato
    | None ->
        let stato = { aperte = []; credito = 0L; applicato = 0L } in
        clienti := M.add nome stato !clienti;
        stato
  in
  let ids_fatture = ref S.empty in
  let stati_fatture =
    List.map
      (fun (f : fattura) ->
        if S.mem f.id_fattura !ids_fatture then
          invalid_arg ("Fattura duplicata: " ^ f.id_fattura);
        if Int64.compare f.residuo 0L <= 0 then
          invalid_arg ("Residuo non positivo: " ^ f.id_fattura);
        ids_fatture := S.add f.id_fattura !ids_fatture;
        let stato = { originale = f; restante = f.residuo } in
        let c = cliente f.cliente in
        c.aperte <- stato :: c.aperte;
        stato)
      fatture
  in
  let ids_incassi = ref S.empty in
  List.iter
    (fun (i : incasso) ->
      if S.mem i.id_incasso !ids_incassi then
        invalid_arg ("Incasso duplicato: " ^ i.id_incasso);
      if Int64.compare i.importo 0L <= 0 then
        invalid_arg ("Incasso non positivo: " ^ i.id_incasso);
      ids_incassi := S.add i.id_incasso !ids_incassi;
      ignore (cliente i.cliente))
    incassi;
  let clienti_credito = ref S.empty in
  List.iter
    (fun (c : credito) ->
      if S.mem c.cliente !clienti_credito then
        invalid_arg ("Credito duplicato per cliente: " ^ c.cliente);
      if Int64.compare c.importo 0L < 0 then
        invalid_arg ("Credito negativo: " ^ c.cliente);
      clienti_credito := S.add c.cliente !clienti_credito;
      (cliente c.cliente).credito <- c.importo)
    crediti_iniziali;
  M.iter
    (fun _ c ->
      c.aperte <-
        List.sort
          (fun a b ->
            let confronto =
              Int.compare a.originale.scadenza b.originale.scadenza
            in
            if confronto <> 0 then confronto
            else String.compare a.originale.id_fattura b.originale.id_fattura)
          c.aperte)
    !clienti;
  let assegnazioni_inverse = ref [] in
  let applica nome c sorgente importo =
    let rec distribuisci disponibile =
      if Int64.compare disponibile 0L <= 0 then disponibile
      else
        match c.aperte with
        | [] -> disponibile
        | f :: resto ->
            let quota =
              if Int64.compare disponibile f.restante < 0 then disponibile
              else f.restante
            in
            f.restante <- Int64.sub f.restante quota;
            c.applicato <- Int64.add c.applicato quota;
            assegnazioni_inverse :=
              { sorgente; id_fattura = f.originale.id_fattura;
                cliente = nome; importo = quota }
              :: !assegnazioni_inverse;
            if f.restante = 0L then c.aperte <- resto;
            distribuisci (Int64.sub disponibile quota)
    in
    distribuisci importo
  in
  (* Tutti i crediti iniziali vengono applicati prima di qualsiasi incasso. *)
  M.iter
    (fun nome c ->
      c.credito <- applica nome c (Credito_iniziale nome) c.credito)
    !clienti;
  List.iter
    (fun (i : incasso) ->
      let c = M.find i.cliente !clienti in
      (* Dopo ogni applicazione, credito positivo implica nessuna fattura
         aperta: non possono quindi rimanere crediti da usare prima di i. *)
      let avanzo = applica i.cliente c (Incasso i.id_incasso) i.importo in
      c.credito <- Int64.add c.credito avanzo)
    incassi;
  let fatture =
    List.map
      (fun s -> { s.originale with residuo = s.restante })
      stati_fatture
    |> List.sort (fun (a : fattura) (b : fattura) ->
           String.compare a.id_fattura b.id_fattura)
  in
  let ordinati = M.bindings !clienti in
  let crediti_finali =
    List.map
      (fun (nome, c) -> ({ cliente = nome; importo = c.credito } : credito))
      ordinati
  in
  let totali_applicati =
    List.map
      (fun (nome, c) ->
        ({ cliente = nome; importo = c.applicato } : totale_applicato))
      ordinati
  in
  { assegnazioni = List.rev !assegnazioni_inverse;
    fatture; crediti_finali; totali_applicati }
