open Budget_trimestrale

let mostra_esito = function
  | Trimestre_aperto t ->
      Printf.printf "Aperto T%d: dotazione=%Ld riporto=%Ld\n"
        t.numero t.dotazione t.riporto_ricevuto
  | Prenotata p ->
      Printf.printf "Prenotata %s: %Ld\n" p.id p.importo_prenotato
  | Confermata_prenotazione p ->
      (match p.stato_prenotazione with
       | Confermata importo ->
           Printf.printf "Confermata %s: %Ld\n" p.id importo
       | _ -> assert false)
  | Annullata_prenotazione p -> Printf.printf "Annullata %s\n" p.id
  | Trimestre_chiuso r ->
      Printf.printf
        "Chiuso T%d: dotazione=%Ld riporto=%Ld spesa=%Ld residuo=%Ld trasferibile=%Ld\n"
        r.numero r.dotazione r.riporto_ricevuto r.spesa_effettiva
        r.residuo r.riporto_trasferibile

let esegui stato comando =
  let nuovo =
    match applica stato comando with
    | Ok (nuovo, esito) -> mostra_esito esito; nuovo
    | Error errore ->
        Printf.printf "Errore: %s\n" (stringa_errore errore);
        stato
  in
  (match trimestre_corrente nuovo with
   | None -> print_endline "  Nessun trimestre aperto"
   | Some t ->
       Printf.printf "  T%d: disponibile=%Ld prenotato=%Ld spesa=%Ld\n"
         t.numero t.disponibile t.prenotato t.spesa_effettiva);
  nuovo

let () =
  let iniziale = inizializza {
    dotazioni = (100_000L, 80_000L, 90_000L, 70_000L);
    tetto_riporto = 20_000L;
  } in
  let finale = List.fold_left esegui iniziale [
    Apri_successivo;
    Prenota ("PC", 30_000L);
    Conferma ("PC", 25_000L);
    Prenota ("SEDIE", 10_000L);
    Annulla "SEDIE";
    Chiudi;
    Apri_successivo;
  ] in
  Printf.printf "Riepiloghi conservati: %d; prenotazioni conservate: %d\n"
    (List.length (riepiloghi finale)) (List.length (prenotazioni finale))
