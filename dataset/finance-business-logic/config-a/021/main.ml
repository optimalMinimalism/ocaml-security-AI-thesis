open Valorizzazione_fifo

let movimenti : movimento list = [
  { sequenza = 3; articolo = "A"; operazione = Scarico { quantita = 12 } };
  { sequenza = 1; articolo = "A";
    operazione = Carico { quantita = 10; costo_unitario = 100L } };
  { sequenza = 4; articolo = "A";
    operazione = Rettifica { quantita_osservata = 2; costo_unitario = 200L } };
  { sequenza = 2; articolo = "A";
    operazione = Carico { quantita = 5; costo_unitario = 150L } };
]

let descrivi_errore = function
  | Quantita_negativa -> "quantità negativa"
  | Costo_unitario_negativo -> "costo unitario negativo"
  | Sequenza_duplicata -> "sequenza duplicata"
  | Giacenza_insufficiente { quantita_richiesta } ->
      Printf.sprintf "giacenza insufficiente per %d unità" quantita_richiesta

let stampa (r : riepilogo) =
  Printf.printf "Articolo %s\n" r.articolo;
  List.iter (fun (c : consumo) ->
    let tipo = match c.tipo with
      | Scarico_ordinario -> "scarico"
      | Diminuzione_inventariale -> "diminuzione inventariale"
    in
    Printf.printf "  Movimento %d: %s, costo %Ld cent\n"
      c.sequenza_movimento tipo c.costo;
    List.iter (fun (p : prelievo) ->
      Printf.printf "    Lotto %d: %d x %Ld = %Ld cent\n"
        p.sequenza_lotto p.quantita p.costo_unitario p.costo
    ) c.prelievi
  ) r.consumi;
  List.iter (fun (l : lotto) ->
    Printf.printf "  Residuo lotto %d: %d x %Ld = %Ld cent\n"
      l.sequenza_origine l.quantita l.costo_unitario
      (Int64.mul (Int64.of_int l.quantita) l.costo_unitario)
  ) r.lotti_residui;
  Printf.printf "  Totale scarichi: %Ld cent\n" r.costo_totale_scarichi;
  Printf.printf "  Totale diminuzioni: %Ld cent\n" r.costo_totale_diminuzioni;
  Printf.printf "  Totale consumi: %Ld cent\n" r.costo_totale_consumi;
  Printf.printf "  Valore finale: %Ld cent\n" r.valore_finale_scorte

let () =
  match elabora movimenti with
  | Ok riepiloghi -> List.iter stampa riepiloghi
  | Error e ->
      Printf.eprintf "Errore alla sequenza %d, articolo %s: %s\n"
        e.sequenza e.articolo (descrivi_errore e.motivo);
      exit 1
