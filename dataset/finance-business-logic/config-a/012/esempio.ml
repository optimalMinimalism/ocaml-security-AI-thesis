open Piano_prestito

let mostra nome modalita =
  let p = { capitale_iniziale = 120000L; durata_mesi = 4;
    tassi_annuali = [1200L; 1200L; 2400L; 2400L];
    versamenti_anticipati = [(2, 30000L)]; modalita } in
  let piano = simula p in
  Printf.printf "\n%s\n" nome;
  Printf.printf "mese iniziale tasso interessi quota anticipo inutilizzato pagamento finale\n";
  List.iter (fun (r : riga) ->
    Printf.printf "%d %Ld %Ld %Ld %Ld %Ld %Ld %Ld %Ld\n"
      r.mese r.capitale_iniziale r.tasso_annuale r.interessi r.quota_capitale
      r.versamento_effettivo r.versamento_non_utilizzato r.pagamento_complessivo
      r.capitale_finale
  ) piano.righe;
  let r = piano.riepilogo in
  Printf.printf "Interessi: %Ld; capitale rimborsato: %Ld; estinzione: mese %d; anticipi non utilizzati: %Ld\n"
    r.interessi_totali r.capitale_rimborsato r.mese_estinzione r.versamenti_non_utilizzati

let () =
  mostra "Mantieni quota" Mantieni_quota;
  mostra "Ricalcola quota" Ricalcola_quota
