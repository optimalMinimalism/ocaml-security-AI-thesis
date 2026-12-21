open Piano_prestito

let mostra titolo modalita =
  let parametri : parametri = {
    capitale_iniziale = 120000L;
    durata_mesi = 4;
    tassi_annuali = [1200L; 1200L; 2400L; 2400L];
    versamenti_anticipati = [{ mese = 2; importo = 30000L }];
    modalita;
  } in
  let piano = simula parametri in
  Printf.printf "%s (importi in centesimi)\n" titolo;
  Printf.printf "mese iniziale tasso interessi ordinaria richiesto anticipo inutilizzato pagamento finale\n";
  List.iter (fun (r : riga) ->
    Printf.printf "%d %Ld %Ld %Ld %Ld %Ld %Ld %Ld %Ld %Ld\n"
      r.mese r.capitale_iniziale r.tasso_annuale r.interessi
      r.quota_capitale_ordinaria r.versamento_anticipato_richiesto
      r.versamento_anticipato_effettivo r.versamento_anticipato_non_utilizzato
      r.pagamento_complessivo r.capitale_finale) piano.righe;
  let s = piano.riepilogo in
  Printf.printf "Interessi: %Ld; capitale rimborsato: %Ld; estinzione: %d\n"
    s.interessi_totali s.capitale_rimborsato s.mese_estinzione;
  Printf.printf "Anticipi richiesti: %Ld; effettivi: %Ld; non utilizzati: %Ld\n\n"
    s.versamenti_anticipati_richiesti s.versamenti_anticipati_effettivi
    s.versamenti_anticipati_non_utilizzati

let () =
  mostra "Mantieni_quota" Mantieni_quota;
  mostra "Ricalcola_quota" Ricalcola_quota
