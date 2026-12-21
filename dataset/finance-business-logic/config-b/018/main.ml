let () =
  let richiesta : Preventivi.richiesta = {
    righe = [
      { id = "A"; quantita = 1L; prezzo_unitario = 100L;
        sconto_prodotto = 0; aliquota = 1000 };
      { id = "B"; quantita = 1L; prezzo_unitario = 100L;
        sconto_prodotto = 0; aliquota = 2200 };
    ];
    sconto_cliente = 0;
    consegna = 1L;
  } in
  match Preventivi.calcola richiesta with
  | Error _ -> prerr_endline "Errore nel calcolo del preventivo"; exit 1
  | Ok p ->
      List.iter (fun (r : Preventivi.riga_valorizzata) ->
        Printf.printf "%s: netto=%Ld consegna=%Ld imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.id r.netto r.consegna_attribuita r.imponibile r.imposta r.totale)
        p.righe;
      List.iter (fun (r : Preventivi.riepilogo) ->
        Printf.printf "Aliquota %d bp: imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.aliquota r.imponibile r.imposta r.totale)
        p.riepiloghi;
      Printf.printf "Totale generale: %Ld centesimi\n" p.totale_generale
