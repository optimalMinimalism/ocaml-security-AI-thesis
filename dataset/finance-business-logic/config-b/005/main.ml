open Liquidazione_fornitori

let nome_stato = function
  | In_attesa -> "In_attesa"
  | Approvata -> "Approvata"
  | Saldata -> "Saldata"
  | Annullata -> "Annullata"

let mostra s =
  List.iter (fun (v : vista_fattura) ->
    Printf.printf "  %s: %s totale=%Ld pagato=%Ld residuo=%Ld\n"
      v.fattura.id_fattura (nome_stato v.stato_fattura)
      v.totale v.pagato v.residuo;
    List.iter (function
      | Prezzo_differente { riferimento; ordinato; fatturato } ->
        Printf.printf "    %s/%s: prezzo ordinato=%Ld fatturato=%Ld\n"
          riferimento.ordine riferimento.riga ordinato fatturato
      | Quantita_insufficiente { riferimento; richiesta; disponibile } ->
        Printf.printf "    %s/%s: richiesta=%d disponibile=%d\n"
          riferimento.ordine riferimento.riga richiesta disponibile
    ) v.motivi_attesa
  ) (fatture s);
  List.iter (fun (o : vista_ordine) ->
    List.iter (fun r ->
      Printf.printf "  %s/%s: ordinate=%d ricevute=%d riservate=%d disponibili=%d\n"
        o.ordine.id_ordine r.id_riga_vista r.ordinate r.ricevute
        r.riservate r.disponibili
    ) o.quantita_righe
  ) (ordini s);
  match debito_residuo s "FORN" with
  | Ok d -> Printf.printf "  Debito FORN=%Ld\n" d
  | Error _ -> failwith "Debito non rappresentabile"

let esegui s nome evento =
  let nuovo, esito = applica s evento in
  Printf.printf "%s: " nome;
  (match esito with
   | Accettato Operazione_eseguita -> print_endline "Accettato"
   | Accettato (Proposta_generata p) ->
     print_endline "Accettato";
     List.iter (fun a ->
       Printf.printf "  Proposta %s=%Ld\n" a.fattura_suggerita a.importo_suggerito
     ) p.assegnazioni;
     Printf.printf "  Budget inutilizzato=%Ld\n" p.budget_inutilizzato
   | Rifiutato _ -> print_endline "Rifiutato");
  mostra nuovo;
  nuovo, esito

let accetta s nome evento =
  let nuovo, esito = esegui s nome evento in
  (match esito with Accettato _ -> () | Rifiutato _ -> failwith nome);
  nuovo

let verifica s id stato residuo =
  let v = List.find (fun v -> v.fattura.id_fattura = id) (fatture s) in
  assert (v.stato_fattura = stato && v.residuo = residuo)

let () =
  let riferimento = { ordine = "O1"; riga = "R1" } in
  let ordine = {
    id_ordine = "O1";
    fornitore_ordine = "FORN";
    righe_ordine = [{ id_riga = "R1"; quantita = 10; prezzo_unitario = 100L }];
  } in
  let fattura id = {
    id_fattura = id;
    fornitore_fattura = "FORN";
    scadenza = 10;
    righe_fattura = [{ riferimento; quantita_fatturata = 6; prezzo_fatturato = 100L }];
  } in
  let s = accetta vuoto "Apertura O1" (Apertura_ordine ordine) in
  let s = accetta s "Acquisizione F1" (Acquisizione_fattura (fattura "F1")) in
  let s = accetta s "Acquisizione F2" (Acquisizione_fattura (fattura "F2")) in
  verifica s "F1" In_attesa 600L;
  verifica s "F2" In_attesa 600L;
  let s = accetta s "Ricezione 6" (Ricezione_merci {
    riferimento_ricezione = riferimento; quantita_ricevuta = 6;
  }) in
  verifica s "F1" Approvata 600L;
  verifica s "F2" In_attesa 600L;
  let s = accetta s "Annullamento F1" (Annullamento_fattura "F1") in
  verifica s "F1" Annullata 600L;
  verifica s "F2" Approvata 600L;
  let richiesta = Richiesta_proposta {
    fornitore_proposta = "FORN"; giorno = 10; budget = 250L;
  } in
  let s_proposta, esito = esegui s "Proposta" richiesta in
  assert (s_proposta == s);
  assert (esito = Accettato (Proposta_generata {
    assegnazioni = [{ fattura_suggerita = "F2"; importo_suggerito = 250L }];
    budget_inutilizzato = 0L;
  }));
  assert (snd (applica s richiesta) = esito);
  let s = accetta s "Pagamento parziale P1" (Registrazione_pagamento {
    id_pagamento = "P1"; fattura_pagata = "F2"; importo = 200L;
  }) in
  verifica s "F2" Approvata 400L;
  assert (debito_residuo s "FORN" = Ok 400L);
  let invariato, esito = esegui s "Annullamento F2 con pagamenti"
    (Annullamento_fattura "F2") in
  assert (invariato == s);
  assert (esito = Rifiutato (Fattura_con_pagamenti "F2"));
  print_endline "Tutte le verifiche superate."
