open Liquidazione_fornitori

let nome_stato = function In_attesa -> "In_attesa" | Approvata -> "Approvata" | Saldata -> "Saldata" | Annullata -> "Annullata"
let mostra s =
  List.iter (fun (v : vista_fattura) -> Printf.printf "%s: %s, totale=%Ld, residuo=%Ld\n" v.fattura.id_fattura (nome_stato v.stato) v.totale v.residuo) (fatture s)
let esegui s e =
  let s, risultato = applica s e in
  (match risultato with
   | Accettato -> print_endline "Accettato"
   | Rifiutato _ -> print_endline "Rifiutato"
   | Proposta p ->
     List.iter (fun (a : assegnazione) -> Printf.printf "Proposta %s: %Ld\n" a.fattura a.importo) p.assegnazioni;
     Printf.printf "Budget inutilizzato: %Ld\n" p.inutilizzato);
  mostra s; s
let () =
  let s = vuoto in
  let s = esegui s (Apertura_ordine { id_ordine = "O1"; fornitore = "F"; righe = [{ id_riga = "R"; quantita = 5; prezzo = 100L }] }) in
  let f id scadenza = { id_fattura = id; fornitore = "F"; scadenza; righe = [{ ordine = "O1"; riga = "R"; quantita = 5; prezzo = 100L }] } in
  let s = esegui s (Acquisizione_fattura (f "A" 1)) in
  let s = esegui s (Acquisizione_fattura (f "B" 2)) in
  let s = esegui s (Ricezione { ordine = "O1"; riga = "R"; quantita = 5 }) in
  let s = esegui s (Annullamento_fattura "A") in
  let s = esegui s (Proposta_pagamento { fornitore = "F"; giorno = 2; budget = 300L }) in
  let s = esegui s (Registrazione_pagamento { id_pagamento = "P1"; fattura = "B"; importo = 200L }) in
  Printf.printf "Debito F: %Ld\n" (debito_fornitore s "F")
