open Preventivi

let () =
  let richiesta : richiesta = {
    righe = [
      { id = "A"; quantita = 1L; prezzo_unitario = 100L;
        sconto_prodotto = 0; aliquota = 1000 };
      { id = "B"; quantita = 1L; prezzo_unitario = 100L;
        sconto_prodotto = 0; aliquota = 2200 };
    ];
    sconto_cliente = 0;
    consegna = 1L;
  } in
  match calcola richiesta with
  | Error e ->
      prerr_endline (descrivi_errore e);
      exit 1
  | Ok p ->
      List.iter (fun (r : riga_valorizzata) ->
        Printf.printf
          "%s: lordo=%Ld netto=%Ld consegna=%Ld imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.prodotto.id r.lordo r.netto r.consegna_attribuita
          r.imponibile r.imposta r.totale
      ) p.righe;
      List.iter (fun (r : riepilogo) ->
        Printf.printf
          "Aliquota %d pb: imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.aliquota r.imponibile r.imposta r.totale
      ) p.riepiloghi;
      Printf.printf "Totale generale: %Ld centesimi\n" p.totale_generale
