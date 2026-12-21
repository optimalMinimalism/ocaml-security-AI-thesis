open Valorizzazione_fifo

let movimenti = [
  { sequenza = 1; articolo = "A"; operazione = Carico { quantita = 5; costo_unitario = 100L } };
  { sequenza = 2; articolo = "A"; operazione = Carico { quantita = 4; costo_unitario = 150L } };
  { sequenza = 3; articolo = "A"; operazione = Scarico { quantita = 7 } };
  { sequenza = 4; articolo = "A"; operazione = Rettifica { quantita_osservata = 1; costo_unitario = 200L } };
]

let () =
  match elabora movimenti with
  | Error _ -> failwith "Errore nei movimenti"
  | Ok riepiloghi -> List.iter (fun (r : riepilogo) ->
      Printf.printf "Articolo %s\n" r.articolo;
      List.iter (fun (c : consumo) ->
        Printf.printf "Consumo %d (%s): %Ld centesimi\n" c.sequenza
          (match c.tipo with Scarico_ordinario -> "scarico" | Diminuzione_inventariale -> "diminuzione") c.costo_totale;
        List.iter (fun (p : prelievo) ->
          Printf.printf "  Lotto %d: %d x %Ld = %Ld\n" p.lotto_sequenza p.quantita p.costo_unitario p.costo_totale) c.prelievi) r.consumi;
      List.iter (fun (l : lotto) ->
        Printf.printf "Residuo lotto %d: %d x %Ld\n" l.sequenza l.quantita l.costo_unitario) r.lotti_residui;
      Printf.printf "Totale consumi: %Ld; valore finale: %Ld centesimi\n" r.costo_totale_consumi r.valore_finale) riepiloghi
