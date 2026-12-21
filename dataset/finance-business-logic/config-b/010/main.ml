open Liquidazione_fornitori

let nome_stato = function In_attesa -> "In_attesa" | Approvata -> "Approvata" | Saldata -> "Saldata" | Annullata -> "Annullata"
let mostra s =
  List.iter (fun (v : vista_fattura) ->
    Printf.printf "  %s: %s, totale=%Ld, residuo=%Ld\n" v.fattura.id_fattura (nome_stato v.stato) v.totale v.residuo) (fatture s);
  List.iter (fun (o : vista_ordine) -> List.iter (fun (r : vista_riga_ordine) ->
    Printf.printf "  %s/%s: ordinata=%d ricevuta=%d riservata=%d\n" o.id_ordine r.id_riga r.ordinata r.ricevuta r.riservata) o.righe) (ordini s);
  Printf.printf "  debito F=%Ld\n" (debito_residuo s "F")
let esegui s etichetta e =
  let s, esito = applica s e in
  Printf.printf "%s: " etichetta;
  (match esito with
   | Accettato -> print_endline "accettato"
   | Rifiutato _ -> print_endline "rifiutato"
   | Proposta p ->
       print_endline "proposta";
       List.iter (fun (a : assegnazione) -> Printf.printf "  %s: %Ld\n" a.fattura a.importo) p.assegnazioni;
       Printf.printf "  budget inutilizzato=%Ld\n" p.budget_inutilizzato);
  mostra s; s
let () =
  let s = vuoto in
  let s = esegui s "ordine" (Apertura_ordine { id_ordine="O"; fornitore="F"; righe=[{ id_riga="R"; quantita=10; prezzo=100L }] }) in
  let r : riga_fattura = { ordine="O"; riga="R"; quantita=5; prezzo=100L } in
  let s = esegui s "fattura A" (Acquisizione_fattura { id_fattura="A"; fornitore="F"; scadenza=10; righe=[r] }) in
  let s = esegui s "fattura B" (Acquisizione_fattura { id_fattura="B"; fornitore="F"; scadenza=11; righe=[r] }) in
  let s = esegui s "ricezione" (Ricezione { ordine="O"; riga="R"; quantita=5 }) in
  let s = esegui s "annullamento A" (Annullamento_fattura "A") in
  let s = esegui s "proposta" (Richiesta_proposta { fornitore="F"; giorno=11; budget=300L }) in
  ignore (esegui s "pagamento" (Registrazione_pagamento { id_pagamento="P"; fattura="B"; importo=200L }))
