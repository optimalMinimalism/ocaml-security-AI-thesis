open Preventivi

let richiesta : richiesta = {
  righe = [
    { id = "A"; quantita = 1L; prezzo_unitario = 100L;
      sconto_prodotto = 0; aliquota = 1000 };
    { id = "B"; quantita = 1L; prezzo_unitario = 100L;
      sconto_prodotto = 0; aliquota = 2000 };
  ];
  sconto_cliente = 0;
  consegna = 1L;
}

let descrivi_errore = function
  | Dato_non_valido messaggio -> messaggio
  | Identificativo_duplicato id -> "Identificativo duplicato: " ^ id
  | Consegna_senza_righe -> "Consegna positiva senza righe"
  | Overflow contesto -> "Overflow int64: " ^ contesto

let () =
  match calcola richiesta with
  | Error e ->
      prerr_endline (descrivi_errore e);
      exit 1
  | Ok p ->
      List.iter (fun (r : riga_valorizzata) ->
        Printf.printf
          "%s: lordo=%Ld netto=%Ld consegna=%Ld imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.prodotto.id r.lordo r.netto r.consegna_attribuita
          r.importi.imponibile r.importi.imposta r.importi.totale)
        p.righe;
      List.iter (fun (r : riepilogo) ->
        Printf.printf "Aliquota %d pb: imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.aliquota r.importi.imponibile r.importi.imposta r.importi.totale)
        p.riepiloghi;
      Printf.printf "Totale generale: imponibile=%Ld imposta=%Ld totale=%Ld\n"
        p.totale_generale.imponibile p.totale_generale.imposta
        p.totale_generale.totale
