open Piano_prestito

let mostra nome modalita =
  let p = simula {
    capitale_iniziale = 120000L; durata_mesi = 4;
    tassi_annuali_bp = [1200; 1200; 2400; 2400];
    versamenti_anticipati = [2, 20000L]; modalita
  } in
  Printf.printf "\n%s\n" nome;
  Printf.printf "mese iniziale tasso interessi quota anticipo inutilizzato pagamento finale\n";
  List.iter (fun (r : riga) ->
    Printf.printf "%d %Ld %d %Ld %Ld %Ld %Ld %Ld %Ld\n"
      r.mese r.capitale_iniziale r.tasso_annuale_bp r.interessi r.quota_capitale
      r.versamento_anticipato r.versamento_non_utilizzato r.pagamento_totale r.capitale_finale
  ) p.righe;
  let r = p.riepilogo in
  Printf.printf "interessi=%Ld rimborsato=%Ld estinzione=%d anticipi_non_utilizzati=%Ld\n"
    r.interessi_totali r.capitale_rimborsato r.mese_estinzione r.versamenti_non_utilizzati

let () =
  mostra "Mantieni_quota" Mantieni_quota;
  mostra "Ricalcola_quota" Ricalcola_quota
