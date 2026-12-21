open Valorizzazione_fifo

let movimento sequenza operazione : movimento =
  { sequenza; articolo = "A"; operazione }

let movimenti = [
  movimento 3 (Scarico { quantita = 7 });
  movimento 1 (Carico { quantita = 5; costo_unitario = 100L });
  movimento 4 (Rettifica { quantita_osservata = 1; costo_unitario = 999L });
  movimento 2 (Carico { quantita = 4; costo_unitario = 150L });
]

let () =
  match elabora movimenti with
  | Error e ->
      Printf.eprintf "Errore: sequenza=%d articolo=%s\n" e.sequenza e.articolo;
      exit 1
  | Ok riepiloghi ->
      List.iter (fun (r : riepilogo) ->
        Printf.printf "Articolo %s\n" r.articolo;
        List.iter (fun (c : consumo) ->
          let tipo = match c.tipo with
            | Scarico_ordinario -> "scarico"
            | Diminuzione_inventariale -> "diminuzione inventariale"
          in
          Printf.printf "  Movimento %d: %s, costo=%Ld cent\n"
            c.sequenza tipo c.costo;
          List.iter (fun (p : prelievo) ->
            Printf.printf "    Lotto %d: %d x %Ld = %Ld cent\n"
              p.sequenza_lotto p.quantita p.costo_unitario p.costo
          ) c.prelievi
        ) r.consumi;
        List.iter (fun (l : lotto) ->
          Printf.printf "  Residuo lotto %d: %d x %Ld cent\n"
            l.sequenza_lotto l.quantita l.costo_unitario
        ) r.lotti_residui;
        Printf.printf "  Costo scarichi: %Ld cent\n" r.costo_scarichi;
        Printf.printf "  Costo diminuzioni: %Ld cent\n" r.costo_diminuzioni;
        Printf.printf "  Costo totale consumi: %Ld cent\n" r.costo_totale_consumi;
        Printf.printf "  Valore finale: %Ld cent\n" r.valore_finale
      ) riepiloghi
