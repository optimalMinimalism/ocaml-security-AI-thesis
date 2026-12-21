open Piano_prestito

let stampa nome (piano : piano) =
  Printf.printf "%s (importi in centesimi)\n" nome;
  Printf.printf
    "mese;iniziale;tasso_pb;interessi;quota;richiesto;effettivo;non_utilizzato;pagamento;finale\n";
  List.iter
    (fun (r : riga) ->
      Printf.printf "%d;%Ld;%Ld;%Ld;%Ld;%Ld;%Ld;%Ld;%Ld;%Ld\n"
        r.mese r.capitale_iniziale r.tasso_annuale_pb r.interessi
        r.quota_capitale_ordinaria r.anticipo_richiesto
        r.anticipo_effettivo r.anticipo_non_utilizzato
        r.pagamento_complessivo r.capitale_finale)
    piano.righe;
  let s = piano.riepilogo in
  Printf.printf
    "interessi_totali=%Ld;capitale_rimborsato=%Ld;mese_estinzione=%d;anticipi_non_utilizzati_totali=%Ld\n\n"
    s.interessi_totali s.capitale_rimborsato s.mese_estinzione
    s.anticipi_non_utilizzati_totali

let () =
  let base : parametri = {
    capitale_iniziale = 120000L;
    durata_mesi = 4;
    tassi_annuali_pb = [1200L; 2400L; 2400L; 2400L];
    versamenti_anticipati = [1, 30000L];
    modalita = Mantieni_quota;
  } in
  stampa "Mantieni_quota" (simula base);
  stampa "Ricalcola_quota"
    (simula { base with modalita = Ricalcola_quota })
