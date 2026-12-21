type centro = {
  codice : string;
  massimale : int64;
}

type peso = {
  codice_centro : string;
  peso : int64;
}

type costo = {
  id : string;
  importo : int64;
  pesi : peso list;
}

type quota = {
  codice_centro : string;
  importo : int64;
}

type ripartizione = {
  id_costo : string;
  quote : quota list;
  non_allocato : int64;
}

type riepilogo = {
  codice_centro : string;
  totale_assegnato : int64;
  capacita_residua : int64;
}

type risultato = {
  ripartizioni : ripartizione list;
  riepiloghi : riepilogo list;
}

type stato = {
  centro : centro;
  mutable residua : int64;
}

let errore messaggio = invalid_arg ("Riparto_costi: " ^ messaggio)

let non_negativo nome valore =
  if Int64.compare valore 0L < 0 then errore (nome ^ " negativo")

let inserisci_univoco tabella chiave valore messaggio =
  if Hashtbl.mem tabella chiave then errore (messaggio ^ chiave);
  Hashtbl.add tabella chiave valore

let ripartisci (centri : centro list) (costi : costo list) : risultato =
  let stati = Hashtbl.create 16 in
  List.iter
    (fun (c : centro) ->
      non_negativo "massimale" c.massimale;
      inserisci_univoco stati c.codice
        { centro = c; residua = c.massimale }
        "codice centro duplicato: ")
    centri;
  (* Valida l'intero input prima di iniziare le assegnazioni. *)
  let identificativi = Hashtbl.create 16 in
  List.iter
    (fun (c : costo) ->
      non_negativo "importo" c.importo;
      inserisci_univoco identificativi c.id () "id costo duplicato: ";
      let visti = Hashtbl.create 16 in
      List.iter
        (fun (p : peso) ->
          non_negativo "peso" p.peso;
          if not (Hashtbl.mem stati p.codice_centro) then
            errore ("centro ignoto: " ^ p.codice_centro);
          inserisci_univoco visti p.codice_centro ()
            ("centro duplicato nel costo " ^ c.id ^ ": "))
        c.pesi)
    costi;
  let elabora (c : costo) : ripartizione =
    let assegnazioni = Hashtbl.create 16 in
    List.iter
      (fun (p : peso) -> Hashtbl.add assegnazioni p.codice_centro 0L)
      c.pesi;
    let assegna (s : stato) quantita =
      let codice = s.centro.codice in
      Hashtbl.replace assegnazioni codice
        (Int64.add (Hashtbl.find assegnazioni codice) quantita);
      s.residua <- Int64.sub s.residua quantita
    in
    let attivi =
      List.filter_map
        (fun (p : peso) ->
          let s = Hashtbl.find stati p.codice_centro in
          if Int64.compare p.peso 0L > 0 && Int64.compare s.residua 0L > 0
          then Some (s, p.peso)
          else None)
        c.pesi
    in
    let rec distribuisci restante attivi =
      if Int64.equal restante 0L then 0L
      else
        match attivi with
        | [] -> restante
        | _ ->
            let somma_pesi =
              List.fold_left (fun somma (_, w) -> Int64.add somma w) 0L attivi
            in
            (* Il confronto tramite quoziente e resto evita di dover
               moltiplicare la capacita per la somma dei pesi. *)
            let supera_capacita (s, w) =
              let prodotto = Int64.mul restante w in
              let intera = Int64.div prodotto somma_pesi in
              let resto = Int64.rem prodotto somma_pesi in
              Int64.compare intera s.residua > 0
              || (Int64.equal intera s.residua && Int64.compare resto 0L > 0)
            in
            let saturi, disponibili = List.partition supera_capacita attivi in
            match saturi with
            | _ :: _ ->
                let nuovo_restante =
                  List.fold_left
                    (fun residuo (s, _) ->
                      let quantita = s.residua in
                      assegna s quantita;
                      Int64.sub residuo quantita)
                    restante saturi
                in
                distribuisci nuovo_restante disponibili
            | [] ->
                (* Tutte le quote razionali rispettano le capacita.
                   Si applica ora il metodo dei maggiori resti. *)
                let quote_razionali =
                  List.map
                    (fun (s, w) ->
                      let prodotto = Int64.mul restante w in
                      (s, Int64.div prodotto somma_pesi,
                       Int64.rem prodotto somma_pesi))
                    attivi
                in
                let somma_intere =
                  List.fold_left
                    (fun somma (s, intera, _) ->
                      assegna s intera;
                      Int64.add somma intera)
                    0L quote_razionali
                in
                let ordinati =
                  List.sort
                    (fun (s1, _, r1) (s2, _, r2) ->
                      let confronto = Int64.compare r2 r1 in
                      if confronto <> 0 then confronto
                      else String.compare s1.centro.codice s2.centro.codice)
                    quote_razionali
                in
                let rec assegna_restanti centesimi = function
                  | _ when Int64.equal centesimi 0L -> ()
                  | (s, _, resto) :: altri ->
                      (* Con capacita intere, un resto positivo implica
                         che rimane spazio per almeno un centesimo. *)
                      if Int64.compare resto 0L <= 0
                         || Int64.compare s.residua 0L <= 0 then
                        failwith "Riparto_costi: invariante dei resti violato";
                      assegna s 1L;
                      assegna_restanti (Int64.sub centesimi 1L) altri
                  | [] ->
                      failwith "Riparto_costi: resti insufficienti"
                in
                assegna_restanti (Int64.sub restante somma_intere) ordinati;
                0L
    in
    let non_allocato = distribuisci c.importo attivi in
    let quote : quota list =
      List.map
        (fun (p : peso) ->
          ({ codice_centro = p.codice_centro;
             importo = Hashtbl.find assegnazioni p.codice_centro } : quota))
        c.pesi
      |> List.sort (fun (a : quota) (b : quota) ->
             String.compare a.codice_centro b.codice_centro)
    in
    { id_costo = c.id; quote; non_allocato }
  in
  (* List.map mantiene l'ordine di elaborazione dei costi. *)
  let ripartizioni = List.map elabora costi in
  let riepiloghi : riepilogo list =
    List.map
      (fun (c : centro) ->
        let s = Hashtbl.find stati c.codice in
        { codice_centro = c.codice;
          totale_assegnato = Int64.sub c.massimale s.residua;
          capacita_residua = s.residua })
      centri
    |> List.sort (fun (a : riepilogo) (b : riepilogo) ->
           String.compare a.codice_centro b.codice_centro)
  in
  { ripartizioni; riepiloghi }
