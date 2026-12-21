open Valorizzazione_fifo

let movimenti = [
  { sequenza = 1; articolo = "A"; operazione = Carico { quantita = 5; costo_unitario = 100L } };
  { sequenza = 2; articolo = "A"; operazione = Carico { quantita = 4; costo_unitario = 150L } };
  { sequenza = 3; articolo = "A"; operazione = Scarico { quantita = 7 } };
  { sequenza = 4; articolo = "A"; operazione = Rettifica { quantita_osservata = 1; costo_unitario = 200L } };
]

let () =
  match elabora movimenti with
  | Error e -> Printf.eprintf "Errore alla sequenza %d, articolo %s: %s\n" e.sequenza e.articolo e.motivo
  | Ok riepiloghi ->
      List.iter (fun (r : riepilogo) ->
        Printf.printf "Articolo %s\n" r.articolo;
        List.iter (fun (c : consumo) ->
          let tipo = match c.tipo with
            | Scarico_ordinario -> "scarico"
            | Diminuzione_inventariale -> "diminuzione inventariale" in
          Printf.printf "  %s sequenza %d: %Ld centesimi\n" tipo c.sequenza c.costo_totale;
          List.iter (fun (p : prelievo) ->
            Printf.printf "    lotto %d: %d x %Ld = %Ld\n"
              p.sequenza_lotto p.quantita p.costo_unitario p.costo_totale) c.prelievi
        ) r.consumi;
        List.iter (fun (l : lotto) ->
          Printf.printf "  residuo lotto %d: %d x %Ld\n"
            l.sequenza_origine l.quantita l.costo_unitario) r.lotti_residui;
        Printf.printf "  costo consumi: %Ld; valore scorte: %Ld centesimi\n"
          r.costo_totale_consumi r.valore_finale_scorte
      ) riepiloghi
