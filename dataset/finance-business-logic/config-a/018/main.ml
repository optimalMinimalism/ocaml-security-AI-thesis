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
  | Error _ -> failwith "Impossibile calcolare il preventivo"
  | Ok p ->
      List.iter (fun (r : riga_valorizzata) ->
        Printf.printf "%s: lordo=%Ld netto=%Ld consegna=%Ld imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.id r.lordo r.netto r.consegna_attribuita r.imponibile r.imposta r.totale)
        p.righe;
      List.iter (fun (r : riepilogo) ->
        Printf.printf "Aliquota %d pb: imponibile=%Ld imposta=%Ld totale=%Ld\n"
          r.aliquota r.imponibile r.imposta r.totale)
        p.riepiloghi;
      Printf.printf "Totale generale: imponibile=%Ld imposta=%Ld totale=%Ld\n"
        p.imponibile p.imposta p.totale

(* Esecuzione: dune exec ./main.exe
   Il centesimo di consegna va ad A: i resti sono uguali e A precede B.
   Totale generale: imponibile=201 imposta=32 totale=233 centesimi. *)
